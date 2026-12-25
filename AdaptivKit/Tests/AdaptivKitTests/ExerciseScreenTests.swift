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
        form.name = "  Fly \n"
        form.equipment = .cable
        form.primaryMuscles = [.known(.chest)]
        let sent = try json(try #require(form.body))
        #expect(sent["name"] as? String == "Fly" && sent["equipment"] as? String == "cable")
        #expect(sent["primary_muscles"] as? [String] == ["chest"])
        for key in ["default_rest_s", "instructions", "secondary_muscles"] {
            #expect(sent[key] is NSNull, "\(key)")
        }
    }

    @Test func zeroRestIsAValueAndTextIsTrimmed() throws {
        var form = ExerciseForm()
        form.name = "Plank"
        form.rest = " 0 "
        form.equipment = .bodyweight
        form.instructions = "\nHold.\n"
        form.primaryMuscles = [.known(.shoulders), .known(.abdominals)]
        let body = try #require(form.body)
        #expect(body.defaultRestS == 0)
        #expect(body.instructions == "Hold.")
        #expect(body.primaryMuscles == [.known(.shoulders), .known(.abdominals)])
    }

    @Test func theCategoryFollowsFromTheMainMuscles() throws {
        func category(_ muscles: Muscle...) -> ServerValue<ExerciseCategory>? {
            var form = ExerciseForm()
            form.name = "A"
            form.equipment = .machine
            form.primaryMuscles = Set(muscles.map { .known($0) })
            return form.body?.category
        }
        #expect(category(.chest, .triceps) == .known(.upperPush))
        #expect(category(.lats, .biceps) == .known(.upperPull))
        #expect(category(.quadriceps) == .known(.lower))
        #expect(category(.abdominals) == .known(.core))
        #expect(category(.hamstrings, .lats) == .known(.fullBody))
    }

    @Test func theEquipmentLeavesTheName() {
        func moved(_ name: String, _ equipment: Equipment? = nil) -> [String] {
            var form = ExerciseForm()
            form.name = name
            form.equipment = equipment
            form.moveEquipmentOutOfName()
            return [form.name, form.equipment?.rawValue ?? "-"]
        }
        #expect(moved("Dumbbell bench press") == ["Bench press", "dumbbell"])
        #expect(moved("Curl with dumbbells") == ["Curl with", "dumbbell"])
        #expect(moved("Bench press") == ["Bench press", "-"])
        // Chosen by hand, or nothing but the equipment: left alone.
        #expect(moved("Barbell row", .cable) == ["Barbell row", "cable"])
        #expect(moved("Machine") == ["Machine", "-"])
        let searched = ExerciseForm(searched: "incline barbell press ")
        #expect(searched.name == "Incline press" && searched.equipment == .barbell)
    }

    @Test func unknownValuesAreKept() throws {
        let item = try decoded(
            ExercisesViewData.self,
            from: edited("exercises") {
                var all = $0["exercises"] as? [[String: Any]] ?? []
                all[0]["category"] = "grip"
                all[0]["equipment"] = "e-z curl bar"
                all[0]["primary_muscles"] = ["tibialis", "calves"]
                $0["exercises"] = all
            }
        ).exercises[0]
        var form = ExerciseForm(item)
        #expect(form.rest == "180" && form.equipment == .other)
        #expect(ExerciseForm.muscleOptions(form.primaryMuscles).last == .unknown("tibialis"))
        let body = try #require(form.body)
        #expect(body.category == .unknown("grip") && body.equipment == "e-z curl bar")
        #expect(body.primaryMuscles == [.known(.calves), .unknown("tibialis")])
        form.equipment = .cable
        form.primaryMuscles = [.known(.calves)]
        #expect(form.body?.category == .known(.lower) && form.body?.equipment == "cable")
    }

    @Test func validation() {
        var form = ExerciseForm()
        #expect(form.problems == [
            .name: "Enter a name", .equipment: "Choose the equipment", .primaryMuscles: "Choose at least one muscle",
        ])
        #expect(form.body == nil)
        form.equipment = .barbell
        form.primaryMuscles = [.known(.chest)]
        form.name = String(repeating: "a", count: 121)
        form.instructions = String(repeating: "a", count: 4001)
        #expect(form.problems.keys.count == 2)
        form.name = String(repeating: "a", count: 120)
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
        errors.clear(.defaultRest)
        #expect(errors.archivedExerciseId == archived)
        // Other equipment makes it another exercise.
        errors.clear(.equipment)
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
        #expect(ExerciseWrite.create(body).savedId(in: library) != nil)
        var other = body
        other.defaultRestS = 90
        #expect(ExerciseWrite.create(other).savedId(in: library) == nil)
        other = body
        other.secondaryMuscles = nil
        #expect(ExerciseWrite.create(other).savedId(in: library) == nil)
        other = body
        other.name = "Front Squat"
        #expect(ExerciseWrite.create(other).savedId(in: library) == nil)
        // An archived exercise of that name is not the one just added.
        var archived = ExerciseForm(try exercise("Parity Archived Lunge"))
        archived.primaryMuscles = [.known(.quadriceps)]
        let lunge = try #require(archived.body)
        #expect(ExerciseWrite.create(lunge).savedId(in: library) == nil)
    }

    @Test func updateArchiveAndRestoreTookEffect() throws {
        let library = try exercises()
        let squatId = try id(squat)
        let lunge = try exercise("Parity Archived Lunge")
        var body = try #require(ExerciseForm(try exercise("Back Squat")).body)
        #expect(ExerciseWrite.update(squatId, body).savedId(in: library) != nil)
        #expect(ExerciseWrite.update(lunge.id, body).savedId(in: library) == nil)
        body.instructions = "New"
        #expect(ExerciseWrite.update(squatId, body).savedId(in: library) == nil)
        #expect(ExerciseWrite.archive(lunge.id).savedId(in: library) != nil)
        #expect(ExerciseWrite.archive(squatId).savedId(in: library) == nil)
        #expect(ExerciseWrite.restore(squatId).savedId(in: library) != nil)
        #expect(ExerciseWrite.restore(lunge.id).savedId(in: library) == nil)
        #expect(ExerciseWrite.restore(squatId).savedId(in: []) == nil)
    }

    // MARK: - Texts

    @Test func recordsPage() throws {
        let content = RecordsContent(try decoded(RecordsViewData.self, from: edited("records") { _ in }))
        #expect(content.since == "Garmin workouts count from Wed, Sep 23, 2026.")
        #expect(!content.isEmpty)
        let squat = try #require(content.lifting.first)
        #expect(squat.name == "Back Squat" && squat.equipment == nil && squat.oneRep == nil)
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
