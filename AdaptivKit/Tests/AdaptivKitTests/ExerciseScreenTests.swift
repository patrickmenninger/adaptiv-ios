import Foundation
import Testing

@testable import AdaptivKit

/// The exercise form, its writes and the texts of the exercise and record screens. The expected strings
/// follow `exercise-form.tsx`, `exercises/[id]/page.tsx` and `records/page.tsx` by hand.
@Suite struct ExerciseScreenTests {
    private let now = Date(timeIntervalSince1970: 1_797_955_200)  // 2026-12-22 16:00 UTC
    private let squat = "c231f974-e759-4985-8da3-9353832720ec"

    private func exercises() throws -> [ExerciseItem] {
        try decoded(ExercisesViewData.self, from: edited("exercises") { _ in }).exercises
    }

    private func exercise(_ name: String) throws -> ExerciseItem {
        try #require(try exercises().first { $0.name == name })
    }

    private func id(_ text: String) throws -> UUID { try #require(UUID(uuidString: text)) }

    private func json(_ body: ExerciseBody) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])
    }

    // MARK: - Form

    @Test func emptyOptionalFieldsAreNull() throws {
        var form = ExerciseForm()
        #expect(form.category == .known(.other))
        form.name = "  Cable Fly \n"
        form.equipment = "   "
        let sent = try json(try #require(form.body))
        #expect(sent["name"] as? String == "Cable Fly")
        #expect(sent["category"] as? String == "other")
        for key in ["equipment", "default_rest_s", "instructions", "primary_muscles", "secondary_muscles"] {
            #expect(sent[key] is NSNull, "\(key)")
        }
    }

    @Test func zeroRestIsAValueAndTextIsTrimmed() throws {
        var form = ExerciseForm()
        form.name = "Plank"
        form.rest = " 0 "
        form.equipment = " mat "
        form.instructions = "\nHold.\n"
        form.primaryMuscles = [.known(.shoulders), .known(.abdominals)]
        let body = try #require(form.body)
        #expect(body.defaultRestS == 0)
        #expect(body.equipment == "mat")
        #expect(body.instructions == "Hold.")
        #expect(body.primaryMuscles == [.known(.abdominals), .known(.shoulders)])
        #expect(body.secondaryMuscles == nil)
    }

    @Test func unknownValuesAreKept() throws {
        let item = try decoded(
            ExercisesViewData.self,
            from: edited("exercises") {
                var all = $0["exercises"] as? [[String: Any]] ?? []
                all[0]["category"] = "grip"
                all[0]["primary_muscles"] = ["tibialis", "calves"]
                $0["exercises"] = all
            }
        ).exercises[0]
        let form = ExerciseForm(item)
        #expect(form.rest == "180")
        #expect(form.categoryOptions.last == .unknown("grip"))
        #expect(ExerciseForm.muscleOptions(form.primaryMuscles).last == .unknown("tibialis"))
        let body = try #require(form.body)
        #expect(body.category == .unknown("grip"))
        #expect(body.primaryMuscles == [.known(.calves), .unknown("tibialis")])
    }

    @Test func validation() {
        var form = ExerciseForm()
        #expect(form.problems == [.name: "Enter a name"])
        #expect(form.body == nil)
        form.name = String(repeating: "a", count: 121)
        form.equipment = String(repeating: "a", count: 61)
        form.instructions = String(repeating: "a", count: 4001)
        #expect(form.problems.keys.count == 3)
        form.name = String(repeating: "a", count: 120)
        form.equipment = ""
        form.instructions = ""
        for bad in ["-1", "3601", "1.5", "ten"] {
            form.rest = bad
            #expect(form.problems == [.defaultRest: "Enter whole seconds from 0 to 3600"], "\(bad)")
        }
        form.rest = "3600"
        #expect(form.problems.isEmpty)
    }

    // MARK: - Errors

    @Test func refusedSentencesGoToTheirFields() {
        let errors = ExerciseFormErrors(
            .refused(
                message: "Please fix the highlighted fields.", details: ["Name is wrong", "Muscle is wrong"],
                issues: [
                    APIIssue(path: [.key("name")]), APIIssue(path: [.key("primary_muscles"), .index(0)]),
                    APIIssue(path: [.key("primary_muscles"), .index(1)]),
                ]))
        #expect(errors.fields == [.name: "Name is wrong", .primaryMuscles: "Muscle is wrong"])
        #expect(errors.message == "Please fix the highlighted fields.")
    }

    @Test func sentencesThatFitNoFieldStayTogether() {
        let errors = ExerciseFormErrors(.refused(message: "Refused.", details: ["One", "Two"], issues: []))
        #expect(errors.fields.isEmpty)
        #expect(errors.message == "Refused.\nOne\nTwo")
    }

    @Test func conflictWithAndWithoutAnArchivedExercise() throws {
        let archived = try id(squat)
        var errors = ExerciseFormErrors(
            .conflict(message: "You have an archived exercise.", archivedExerciseId: archived))
        #expect(errors.fields == [.name: "You have an archived exercise."])
        #expect(errors.archivedExerciseId == archived)
        errors.clear(.equipment)
        #expect(errors.archivedExerciseId == archived)
        errors.clear(.name)
        #expect(errors == ExerciseFormErrors())
        let taken = ExerciseFormErrors(.conflict(message: "Taken.", archivedExerciseId: nil))
        #expect(taken.fields == [.name: "Taken."])
        #expect(taken.archivedExerciseId == nil)
    }

    // MARK: - Took effect

    @Test func createTookEffectOnlyWithEveryField() throws {
        let library = try exercises()
        let form = ExerciseForm(try exercise("Back Squat"))
        let body = try #require(form.body)
        #expect(ExerciseWrite.create(body).tookEffect(in: library))
        var other = body
        other.defaultRestS = 90
        #expect(!ExerciseWrite.create(other).tookEffect(in: library))
        other = body
        other.secondaryMuscles = nil
        #expect(!ExerciseWrite.create(other).tookEffect(in: library))
        other = body
        other.name = "Front Squat"
        #expect(!ExerciseWrite.create(other).tookEffect(in: library))
        // An archived exercise of that name is not the one just added.
        let lunge = try #require(ExerciseForm(try exercise("Parity Archived Lunge")).body)
        #expect(!ExerciseWrite.create(lunge).tookEffect(in: library))
    }

    @Test func updateArchiveAndRestoreTookEffect() throws {
        let library = try exercises()
        let squatId = try id(squat)
        let lunge = try exercise("Parity Archived Lunge")
        var body = try #require(ExerciseForm(try exercise("Back Squat")).body)
        #expect(ExerciseWrite.update(squatId, body).tookEffect(in: library))
        #expect(!ExerciseWrite.update(lunge.id, body).tookEffect(in: library))
        body.instructions = "New"
        #expect(!ExerciseWrite.update(squatId, body).tookEffect(in: library))
        #expect(ExerciseWrite.archive(lunge.id).tookEffect(in: library))
        #expect(!ExerciseWrite.archive(squatId).tookEffect(in: library))
        #expect(ExerciseWrite.restore(squatId).tookEffect(in: library))
        #expect(!ExerciseWrite.restore(lunge.id).tookEffect(in: library))
        #expect(!ExerciseWrite.restore(squatId).tookEffect(in: []))
    }

    // MARK: - Texts

    @Test func rows() throws {
        let squatRow = ExerciseRowSummary(try exercise("Back Squat"))
        #expect(squatRow.meta == "barbell · Quadriceps")
        #expect(squatRow.accessibilityLabel == "Back Squat, barbell, Quadriceps")
        let fly = ExerciseRowSummary(try exercise("Parity Archived Fly"))
        #expect(fly.meta == "cable · Muscles not set")
        #expect(fly.accessibilityLabel == "Parity Archived Fly, cable, Muscles not set, Archived")
    }

    @Test func historyRows() throws {
        let view = try decoded(
            ExerciseDetailViewData.self,
            from: edited("exercise") {
                var history = $0["history"] as? [[String: Any]] ?? []
                history[0]["status"] = "incomplete"
                history[0]["topSet"] = NSNull()
                history[0]["sets"] = [["reps": 8, "weight_kg": NSNull(), "rpe": NSNull()]]
                history[0]["notes"] = ["Felt good"]
                $0["history"] = history
            })
        let row = ExerciseHistoryRowSummary(view.history[0], unit: view.unit, timeZone: view.timezone, now: now)
        #expect(row.when == "Thu, Dec 17 · 6:36 AM")
        #expect(row.isIncomplete)
        #expect(row.sets == ["8 × BW"])
        #expect(row.topSet == "Top set: —")
        #expect(
            row.accessibilityLabel
                == "Lower Body Strength, Incomplete, Thu, Dec 17, 6:36 AM, 8 × BW, Note: Felt good, Top set: —")
    }

    @Test func exerciseRecordsUnreadableIsNotNone() throws {
        func records(_ value: Any) throws -> ExerciseRecords {
            ExerciseRecords(
                try decoded(ExerciseDetailViewData.self, from: edited("exercise") { $0["records"] = value }))
        }
        #expect(try records(NSNull()) == .unreadable)
        #expect(try records([Any]()) == .lines([]))
        let recorded = try decoded(ExerciseDetailViewData.self, from: edited("exercise") { _ in })
        guard case .lines(let lines) = ExerciseRecords(recorded) else {
            Issue.record("no record lines")
            return
        }
        #expect(lines.map(\.title) == ["Best set volume"])
        #expect(lines.first?.meta == "Thu, Dec 10, 2026")
        #expect(lines.first?.value == "600 kg")
        #expect(lines.first?.note == "6 × 100 kg")
    }

    @Test func recordsPage() throws {
        let content = RecordsContent(try decoded(RecordsViewData.self, from: edited("records") { _ in }))
        #expect(content.since == "Garmin workouts count from Wed, Sep 23, 2026.")
        #expect(!content.isEmpty)
        let squat = try #require(content.lifting.first)
        #expect(squat.name == "Back Squat" && squat.oneRep == nil)
        #expect(squat.bestSet?.value == "100 kg × 6")
        #expect(squat.bestSet?.destination != nil)
        let runs = content.cardio(.run)
        #expect(runs.map(\.title).prefix(2) == ["1 mile", "5K"])
        #expect(runs.first?.record?.value == "8:00")
        #expect(runs.last?.record == nil)
        #expect(content.cardio(.swim).allSatisfy { $0.record == nil })
        #expect(content.cardio(.lifting).isEmpty)
    }

    @Test func recordDatesNameTheYearOnlyWhenItIsNotThisOne() throws {
        let view = try decoded(RecordsViewData.self, from: edited("records") { _ in })
        let december = Date(timeIntervalSince1970: 1_798_000_000)  // 23 Dec 2026
        #expect(RecordsContent(view, now: december).cardio(.run).first?.record?.date == "15 Dec")
        let later = december.addingTimeInterval(40 * 86_400)
        #expect(RecordsContent(view, now: later).cardio(.run).first?.record?.date == "15 Dec 2026")
    }

    @Test func emptyRecords() throws {
        let content = RecordsContent(
            try decoded(
                RecordsViewData.self,
                from: edited("records") {
                    $0["cardio"] = [Any]()
                    $0["strength"] = [Any]()
                    $0["recordsSince"] = NSNull()
                }))
        #expect(content.isEmpty)
        #expect(content.since == nil)
    }
}
