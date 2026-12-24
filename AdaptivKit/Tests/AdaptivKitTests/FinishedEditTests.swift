import Foundation
import Testing

@testable import AdaptivKit

private func instant(_ text: String) throws -> Date {
    try #require(Instant(text)).date
}

/// The cases of `domain/sessions/time-edit.test.ts`, and those of the form.
@Suite struct TimeEditTests {
    private let newYork = "America/New_York"

    private func local(_ text: String, _ zone: String) throws -> String? {
        TimeEdit.dateTimeLocal(try instant(text), timeZone: zone)
    }

    @Test func wallClocks() throws {
        #expect(try local("2026-07-01T11:00:00Z", newYork) == "2026-07-01T07:00")
        #expect(try local("2026-12-01T12:00:00Z", newYork) == "2026-12-01T07:00")
        #expect(try local("2026-07-01T11:00:00Z", "Pacific/Auckland") == "2026-07-01T23:00")
        #expect(try local("2026-07-01T04:00:00Z", newYork) == "2026-07-01T00:00")
        #expect(try local("2026-07-01T04:00:00Z", "Nowhere/Town") == nil)
    }

    @Test func daylightSaving() throws {
        // The clocks jump from 2:00 to 3:00 on 8 March and repeat 1:00 to 2:00 on 1 November.
        #expect(try local("2026-03-08T06:59:00Z", newYork) == "2026-03-08T01:59")
        #expect(try local("2026-03-08T07:00:00Z", newYork) == "2026-03-08T03:00")
        #expect(try local("2026-11-01T05:30:00Z", newYork) == "2026-11-01T01:30")
        #expect(try local("2026-11-01T06:30:00Z", newYork) == "2026-11-01T01:30")
        #expect(try local("2026-11-01T07:00:00Z", newYork) == "2026-11-01T02:00")
    }

    @Test func durations() {
        #expect(TimeEdit.parseDuration("1:30") == 5400)
        #expect(TimeEdit.parseDuration(" 0:05 ") == 300)
        #expect(TimeEdit.parseDuration("45") == 2700)
        for bad in ["", "abc", "1:75", "1:5", "-3", "1.5", "1:30:00", ":30", "1000:00", "100000"] {
            #expect(TimeEdit.parseDuration(bad) == nil, "\(bad)")
        }
        #expect(TimeEdit.formatDuration(5400) == "1:30")
        #expect(TimeEdit.formatDuration(59) == "0:00")
        #expect(TimeEdit.parseDuration(TimeEdit.formatDuration(3660)) == 3660)
    }

    private func form(_ activeDurationS: Int? = 3991) throws -> EditTimeForm {
        try #require(
            EditTimeForm(
                startedAt: try instant("2026-12-17T11:36:25Z"), activeDurationS: activeDurationS,
                timeZone: newYork))
    }

    private func problem(_ change: (inout EditTimeForm) -> Void) throws -> String? {
        var form = try form()
        change(&form)
        do throws(EditTimeForm.Problem) {
            _ = try form.body()
            return nil
        } catch {
            return error.message
        }
    }

    @Test func untouchedFieldsAreNull() throws {
        var form = try form()
        #expect(form.duration == "1:06")
        #expect(try form.body() == TimesBody(startedLocal: nil, activeDurationS: nil))
        form.duration = "1:10"
        #expect(try form.body() == TimesBody(startedLocal: nil, activeDurationS: 4200))
        // Within the same minute, the stored seconds survive.
        form.start = try instant("2026-12-17T11:36:00Z")
        #expect(try form.body().startedLocal == nil)
        form.start = try instant("2026-12-17T11:00:00Z")
        form.reason = "  wrong start  "
        #expect(
            try form.body()
                == TimesBody(startedLocal: "2026-12-17T06:00", activeDurationS: 4200, reason: "wrong start"))
        var unknown = try self.form(nil)
        unknown.start = try instant("2026-12-17T11:00:00Z")
        #expect(try unknown.body().activeDurationS == nil)
    }

    @Test func refusals() throws {
        #expect(try problem { $0.duration = "abc" } == "Enter the duration as h:mm, for example 1:15.")
        #expect(try problem { $0.duration = "0" } == "Duration must be at least 1 minute.")
        #expect(try problem { $0.duration = "48:01" } == "Duration must be at most 48 hours.")
        #expect(try problem { $0.duration = "48:00" } == nil)
        #expect(
            try problem { $0.reason = String(repeating: "x", count: 501) }
                == "Reason must be at most 500 characters.")
    }
}

/// Order, newest wins, and a failure keeps the value.
@Suite struct NotesAutosaveTests {
    private let start = SessionNotesInput(perceivedEffortRpe: 7.5, feeling: 4)

    private func edited(_ autosave: inout NotesAutosave, _ change: (inout SessionNotesInput) -> Void) {
        var next = autosave.value
        change(&next)
        autosave.edit(next)
    }

    @Test func savesOneAfterAnotherAndTheNewestWins() {
        var autosave = NotesAutosave(start)
        #expect(autosave.begin() == nil, "nothing to send")
        edited(&autosave) { $0.feeling = 5 }
        let first = autosave.begin()
        #expect(first?.feeling == 5)
        #expect(first?.perceivedEffortRpe == 7.5)
        #expect(autosave.status == .saving)
        edited(&autosave) { $0.notes = "a" }
        edited(&autosave) { $0.notes = "ab" }
        #expect(autosave.begin() == nil, "one at a time")
        autosave.succeeded()
        #expect(autosave.value.notes == "ab", "an old answer never overwrites newer typing")
        #expect(autosave.status == .idle)
        #expect(autosave.begin()?.notes == "ab")
        autosave.succeeded()
        #expect(autosave.status == .saved)
        #expect(!autosave.isDirty)
        edited(&autosave) { $0.fatigue = 1 }
        #expect(autosave.status == .idle)
    }

    @Test func aFailureKeepsTheValue() {
        var autosave = NotesAutosave(start)
        edited(&autosave) { $0.notes = "typed" }
        _ = autosave.begin()
        autosave.failed("No.")
        #expect(autosave.status == .failed("No."))
        #expect(autosave.value.notes == "typed")
        // A reload does not replace it.
        autosave.loaded(start, since: autosave.mark)
        #expect(autosave.value.notes == "typed")
        #expect(autosave.begin()?.notes == "typed", "tried again")
    }

    @Test func goingBackAfterAFailureIsStillSent() {
        var autosave = NotesAutosave(start)
        edited(&autosave) { $0.feeling = 1 }
        _ = autosave.begin()
        autosave.failed("Lost")
        // It may have been stored.
        edited(&autosave) { $0.feeling = 4 }
        #expect(autosave.begin()?.feeling == 4)
    }

    @Test func aReloadThatHoldsTheValueClearsTheFailure() {
        var autosave = NotesAutosave(start)
        edited(&autosave) { $0.notes = "kept " }
        _ = autosave.begin()
        autosave.failed("Lost")
        var server = start
        server.notes = "kept"
        autosave.loaded(server, since: autosave.mark)
        #expect(autosave.status == .saved)
        #expect(!autosave.isDirty)
        #expect(autosave.value.notes == "kept ", "the server trims; the field keeps what was typed")
    }

    @Test func answersAreAppliedOnlyWhenNothingHappenedSince() {
        var autosave = NotesAutosave(start)
        var other = start
        other.feeling = 2
        let before = autosave.mark
        edited(&autosave) { $0.feeling = 5 }
        _ = autosave.begin()
        autosave.loaded(other, since: autosave.mark)
        #expect(autosave.value.feeling == 5, "while sending")
        autosave.succeeded()
        autosave.loaded(other, since: before)
        #expect(autosave.value.feeling == 5, "asked for before the save")
        autosave.loaded(other, since: autosave.mark)
        #expect(autosave.value.feeling == 2, "changed elsewhere")
    }
}

/// The cases of `domain/sessions/copy.test.ts`.
@Suite struct SessionCopyTests {
    private func id(_ n: Int) -> String { "00000000-0000-4000-8000-\(String(format: "%012d", n))" }
    private func uuid(_ n: Int) throws -> UUID { try #require(UUID(uuidString: id(n))) }

    private func value<T: Decodable>(_ type: T.Type, _ object: Any) throws -> T {
        try decoded(type, from: JSONSerialization.data(withJSONObject: object))
    }

    private func plan(steps: [[String: Any]] = []) throws -> PlanAt.Workout {
        let set: [String: Any] = ["id": id(11), "reps": 5, "weight_kg": 100, "rpe": 8]
        var second = set
        second["id"] = id(12)
        return try value(
            PlanAt.Workout.self,
            [
                "revision": 2, "steps": steps,
                "exercises": [["id": id(10), "exercise_id": id(1), "rest_s": 120, "sets": [set, second]]],
            ])
    }

    private func block(_ n: Int, _ exercise: Int, planned: Int? = nil, position: Int) throws -> SessionBlock {
        try value(
            SessionBlock.self,
            [
                "id": id(100 + n), "exercise_id": id(exercise),
                "planned_exercise_id": planned.map { id($0) as Any } ?? NSNull(), "position": position,
            ])
    }

    private func set(
        _ block: Int, _ position: Int, reps: Int = 5, weight: Double? = 100, rpe: Double? = 8
    ) throws -> LoggedSet {
        try value(
            LoggedSet.self,
            [
                "id": id(1000 + block * 100 + position), "session_exercise_id": id(100 + block),
                "exercise_id": id(1), "position": position, "reps": reps,
                "weight_kg": weight.map { $0 as Any } ?? NSNull(), "rpe": rpe.map { $0 as Any } ?? NSNull(),
                "completed_at": "2026-10-31T10:00:00Z",
            ])
    }

    private func exercises(_ workout: WorkoutDraft) -> [InputExercise] {
        if case .strength(let exercises) = workout.content { exercises } else { [] }
    }

    private func steps(_ workout: WorkoutDraft) -> [InputStep] {
        if case .cardio(_, let steps) = workout.content { steps } else { [] }
    }

    private func strength(
        title: String? = "Leg day", plan: PlanAt.Workout?, blocks: [SessionBlock], sets: [LoggedSet],
        fromGarmin: Bool = false
    ) throws -> WorkoutDraft {
        try SessionCopy.strength(title: title, plan: plan, blocks: blocks, sets: sets, fromGarmin: fromGarmin)
    }

    @Test func loggedSetsBecomeTargetsWithThePlannedRest() throws {
        let workout = try strength(
            plan: plan(), blocks: [block(1, 1, planned: 10, position: 0)],
            sets: [set(1, 0, reps: 6, weight: 102.5, rpe: 9)])
        #expect(workout.title == "Leg day")
        #expect(workout.instructions == nil && workout.plannedDurationS == nil)
        #expect(
            try exercises(workout) == [
                InputExercise(
                    exerciseId: uuid(1), restS: 120,
                    sets: [InputSet(targetReps: 6, targetWeightKg: 102.5, targetRpe: 9)])
            ])
    }

    @Test func setsAndBlocksKeepTheirOrder() throws {
        let extra = try strength(
            plan: plan(), blocks: [block(1, 1, planned: 10, position: 0)],
            sets: [set(1, 2, reps: 3), set(1, 0, reps: 5), set(1, 1, reps: 4)])
        #expect(exercises(extra).first?.sets.map(\.targetReps) == [5, 4, 3])

        let unplanned = try strength(
            plan: plan(), blocks: [block(2, 2, position: 1), block(1, 1, planned: 10, position: 0)],
            sets: [set(1, 0), set(2, 0, reps: 8, weight: 60, rpe: nil)])
        #expect(try exercises(unplanned).map(\.exerciseId) == [uuid(1), uuid(2)])
        #expect(exercises(unplanned).map(\.restS) == [120, nil])

        let twice = try strength(
            title: nil, plan: plan(),
            blocks: [block(1, 2, position: 0), block(2, 1, position: 1), block(3, 2, position: 2)],
            sets: [set(1, 0), set(2, 0), set(3, 0)])
        #expect(twice.title == "Strength")
        #expect(try exercises(twice).map(\.exerciseId) == [uuid(2), uuid(1), uuid(2)])
    }

    @Test func missingValuesStayMissing() throws {
        let workout = try strength(
            plan: nil, blocks: [block(1, 2, position: 0)],
            sets: [set(1, 0, reps: 10, weight: nil, rpe: nil), set(1, 1, reps: 0, weight: 80, rpe: nil)])
        #expect(
            exercises(workout).first?.sets == [
                InputSet(targetReps: 10), InputSet(targetWeightKg: 80),
            ])
        let empty = try strength(plan: plan(), blocks: [block(1, 1, planned: 10, position: 0)], sets: [])
        #expect(exercises(empty).isEmpty)
    }

    @Test func tooMuchIsRefused() throws {
        let sets = try (0..<21).map { try set(1, $0) }
        #expect(throws: SessionCopy.Problem.self) {
            try strength(plan: nil, blocks: [block(1, 1, position: 0)], sets: sets)
        }
        let blocks = try (0..<31).map { try block($0, 1, position: $0) }
        let one = try (0..<31).map { try set($0, 0) }
        #expect(throws: SessionCopy.Problem.self) { try strength(plan: nil, blocks: blocks, sets: one) }
    }

    @Test func aGarminSessionRepeatsItsPlan() throws {
        let workout = try strength(plan: plan(), blocks: [], sets: [], fromGarmin: true)
        let target = InputSet(targetReps: 5, targetWeightKg: 100, targetRpe: 8)
        #expect(try exercises(workout) == [InputExercise(exerciseId: uuid(1), restS: 120, sets: [target, target])])
        #expect(try exercises(strength(plan: nil, blocks: [], sets: [], fromGarmin: true)).isEmpty)
    }

    private func step(
        _ name: String, _ type: String, parent: String? = nil, repeats: Int? = nil, seconds: Int? = nil,
        targets: [[String: Any]] = [], notes: String? = nil, exercise: Int? = nil
    ) -> [String: Any] {
        [
            "id": name, "parent_step_id": parent.map { $0 as Any } ?? NSNull(), "step_type": type,
            "repeat_count": repeats.map { $0 as Any } ?? NSNull(),
            "duration_s": seconds.map { $0 as Any } ?? NSNull(), "distance_m": NSNull(), "targets": targets,
            "notes": notes.map { $0 as Any } ?? NSNull(), "exercise_id": exercise.map { id($0) as Any } ?? NSNull(),
        ]
    }

    private func cardioSteps() throws -> [SessionStep] {
        try value(
            [SessionStep].self,
            [
                step(
                    "s1", "warmup", seconds: 300, targets: [["metric": "hr_zone", "low": 1, "high": 2]],
                    notes: "easy"),
                step("s2", "repeat", repeats: 4),
                step("s3", "active", parent: "s2", seconds: 60, exercise: 3),
                step("s4", "recovery", parent: "s2", seconds: 30),
            ])
    }

    private func cardio(sport: String? = "other", title: String? = "Intervals", planned: Int? = nil) throws
        -> WorkoutDraft
    {
        SessionCopy.cardio(title: title, sport: sport, steps: try cardioSteps(), plannedDurationS: planned)
    }

    @Test func cardioCopiesTheSteps() throws {
        let workout = try cardio()
        #expect(workout.title == "Intervals")
        #expect(workout.plannedDurationS == 300 + 4 * 90)
        guard case .cardio(let sport, let tree) = workout.content else {
            Issue.record("not cardio")
            return
        }
        #expect(sport == .known(.other))
        #expect(tree.count == 2)
        #expect(tree.first?.targets.map(\.low) == [1])
        #expect(tree.first?.notes == "easy")
        #expect(tree.last?.children.map(\.stepType) == [.known(.active), .known(.recovery)])
        #expect(try tree.last?.children.map(\.exerciseId) == [uuid(3), nil])
    }

    @Test func theTypedTimeSportAndTitle() throws {
        #expect(try cardio(planned: 2700).plannedDurationS == 2700)
        #expect(try cardio(sport: "run", planned: 2700).plannedDurationS == 2700)
        #expect(try cardio(sport: "run").plannedDurationS == 660)
        #expect(try steps(cardio(sport: "run")).last?.children.first?.exerciseId == nil)
        #expect(try cardio(sport: "run", title: nil).title == "Run")

        let empty = SessionCopy.cardio(title: nil, sport: nil, steps: [], plannedDurationS: nil)
        #expect(empty.title == "Cardio")
        #expect(empty.plannedDurationS == nil)
        #expect(empty.content == .cardio(sport: .known(.other), steps: []))
    }

    @Test func oneWrongTargetDropsThemAll() throws {
        let rows = try value(
            [SessionStep].self,
            [
                step(
                    "s1", "active", seconds: 60,
                    targets: [
                        ["metric": "hr_zone", "low": 2, "high": 2], ["metric": "hr_zone", "low": 9, "high": 9],
                    ])
            ])
        let workout = SessionCopy.cardio(title: "A", sport: "run", steps: rows, plannedDurationS: nil)
        #expect(steps(workout).first?.targets == [])
    }
}

/// Which actions a finished workout offers, from the recorded answers.
@Suite struct FinishedActionsTests {
    private func actions(_ name: String, _ change: (inout [String: Any]) -> Void = { _ in }) throws
        -> FinishedActions
    {
        let data = try decoded(SessionViewData.self, from: edited(name, change))
        guard case .finished(let workout) = FinishedWorkoutPage(data) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "not finished"))
        }
        return workout.actions
    }

    @Test func strength() throws {
        let actions = try actions("session-strength")
        #expect(actions.results == nil)
        #expect(actions.notes == SessionNotesInput(perceivedEffortRpe: 9, feeling: 4, fatigue: 2, painLevel: 0))
        #expect(
            actions.editTime?.summary
                == "Started 17 Dec 2026, 6:36 AM, ended 17 Dec 2026, 7:42 AM, active 1:06:31.")
        #expect(actions.copyText.contains("weights you logged"))
        guard case .ready(let workout)? = actions.template, case .strength(let exercises) = workout.content else {
            Issue.record("no template")
            return
        }
        #expect(workout.title == "Lower Body Strength")
        #expect(exercises.map(\.restS) == [180, 120, 90, 60])
        #expect(exercises.map(\.sets.count) == [4, 3, 3, 3])
        #expect(
            exercises.first?.sets.first == InputSet(targetReps: 6, targetWeightKg: 100, targetRpe: 8.5))
    }

    @Test func cardio() throws {
        let actions = try actions("session-cardio")
        #expect(actions.results?.saved?.durationS == 2810)
        #expect(actions.results?.sport == "run")
        #expect(actions.notes.perceivedEffortRpe == 8.5)
        #expect(actions.editTime != nil)
        guard case .ready(let workout)? = actions.template, case .cardio(let sport, let steps) = workout.content
        else {
            Issue.record("no template")
            return
        }
        #expect(sport == .known(.run))
        #expect(workout.plannedDurationS == 3600)
        #expect(steps.map(\.stepType) == [.known(.warmup), .known(.repeat), .known(.cooldown)])
        #expect(steps[1].children.map(\.stepType) == [.known(.active), .known(.recovery)])
    }

    @Test func aGarminRecordingOffersNeitherTimesNorATemplate() throws {
        let actions = try actions("session-garmin")
        #expect(actions.editTime == nil)
        #expect(actions.template == nil)
        #expect(actions.results != nil)
    }

    @Test func abandonedAndEmpty() throws {
        let actions = try actions("session-cardio") {
            edit(&$0, "session") { $0["status"] = "abandoned" }
            edit(&$0, "doneSteps") { $0["steps"] = [Any]() }
        }
        #expect(actions.results == nil)
        #expect(actions.editTime == nil)
        #expect(actions.template == nil)
    }
}
