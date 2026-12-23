import Foundation
import Testing

@testable import AdaptivKit

/// Ports of `builder.test.ts`, the strength cases of `plan-issues.test.ts` and `adhoc.test.ts`, and the
/// day picker's cases of `assign-days.test.ts`; then what the screen does to a draft.
struct StrengthDraftTests {
    private static func uuid(_ number: Int) -> UUID {
        UUID(uuidString: "b0000000-0000-4000-8000-\(String(format: "%012d", number))") ?? UUID()
    }

    private static let exerciseId = uuid(10)
    private static let date = CalendarDate("2026-11-02")!

    /// One exercise with two sets, stored out of order.
    private static func plan(
        duration: Int? = 3600, goal: UUID? = nil, phase: UUID? = nil, time: String? = nil
    ) throws -> WorkoutPlan {
        func set(_ id: Int, _ position: Int, max: Int?, kg: Double, rpe: Int?) -> [String: Any] {
            [
                "id": uuid(id).uuidString, "position": position, "target_reps": 5,
                "target_reps_max": max ?? NSNull() as Any, "target_weight_kg": kg,
                "target_rpe": rpe ?? NSNull() as Any,
            ]
        }
        let object: [String: Any] = [
            "id": uuid(100).uuidString, "scheduled_date": "2026-11-02", "scheduled_time": time ?? NSNull() as Any,
            "original_scheduled_date": "2026-11-02", "kind": "strength", "sport": NSNull(), "title": "Lower",
            "instructions": NSNull(), "planned_duration_s": duration ?? NSNull() as Any,
            "goal_id": goal?.uuidString ?? NSNull() as Any, "phase_id": phase?.uuidString ?? NSNull() as Any,
            "status": "planned", "status_reason": NSNull(), "revision": 2, "origin": "user",
            "replaced_by_planned_workout_id": NSNull(), "template_id": NSNull(), "planned_cardio_steps": [Any](),
            "planned_exercises": [
                [
                    "id": uuid(2).uuidString, "exercise_id": exerciseId.uuidString, "position": 0, "rest_s": 120,
                    "instructions": NSNull(),
                    "planned_sets": [
                        set(4, 1, max: nil, kg: 100, rpe: 8), set(1, 0, max: 8, kg: 102.06, rpe: nil),
                    ],
                ]
            ],
        ]
        return try decoded(WorkoutPlan.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func exercises(_ workout: ScheduledWorkout) throws -> [InputExercise] {
        guard case .strength(let exercises) = workout.workout.content else {
            Issue.record("not strength")
            return []
        }
        return exercises
    }

    private func problems(_ draft: StrengthDraft, _ unit: WeightUnit = .kg) -> PlanProblems {
        do {
            _ = try draft.workout(unit: unit, names: [Self.exerciseId: "Back Squat"])
            return PlanProblems()
        } catch {
            return error
        }
    }

    private func draft(_ sets: [DraftSet], restS: String = "") -> StrengthDraft {
        var draft = StrengthDraft.new(on: Self.date)
        draft.exercises = [DraftExercise(exerciseId: Self.exerciseId, restS: restS, sets: sets)]
        return draft
    }

    // MARK: - builder.test.ts

    @Test func loadingOrdersByPositionKeepsIdsAndConverts() throws {
        let value = StrengthDraft(try Self.plan(), unit: .lb)
        #expect(value.details.durationMinutes == "60")
        #expect(value.exercises[0].rowId == Self.uuid(2))
        #expect(value.exercises[0].sets.map(\.rowId) == [Self.uuid(1), Self.uuid(4)])
        #expect(value.exercises[0].sets[0].targetWeight == "225")
        #expect(value.exercises[0].sets[0].targetRpe == "")
    }

    @Test func anUntouchedEditKeepsIdsAndStoredValues() throws {
        for unit in WeightUnit.allCases {
            let workout = try StrengthDraft(try Self.plan(), unit: unit).workout(unit: unit, names: [:])
            #expect(workout.workout.plannedDurationS == 3600)
            let exercise = try #require(try exercises(workout).first)
            #expect(exercise.id == Self.uuid(2))
            #expect(exercise.sets.map(\.id) == [Self.uuid(1), Self.uuid(4)])
            #expect(exercise.sets.map(\.targetWeightKg) == [102.06, 100])
        }
    }

    @Test func editedWeightsAreConvertedAndEmptiesAreNil() throws {
        var value = StrengthDraft(try Self.plan(), unit: .lb)
        value.exercises[0].sets[0].targetWeight = "135"
        value.exercises[0].sets[0].targetRepsMax = ""
        let workout = try value.workout(unit: .lb, names: [:])
        let set = try #require(try exercises(workout).first?.sets.first)
        #expect(set.targetWeightKg == 61.23)
        #expect(set.targetRepsMax == nil)
        #expect(workout.goalId == nil)
        #expect(workout.workout.instructions == nil)
    }

    @Test func aWeightTypedBackSendsTheStoredValueAgain() throws {
        var value = StrengthDraft(try Self.plan(), unit: .lb)
        let loaded = value.payload(unit: .lb)
        value.exercises[0].sets[0].targetWeight = "230"
        #expect(value.payload(unit: .lb) != loaded)
        value.exercises[0].sets[0].targetWeight = " 225 "
        #expect(value.payload(unit: .lb) == loaded)
    }

    @Test func newRowsHaveNoIdsAndKeepTheirOrder() throws {
        let value = draft([
            DraftSet(targetReps: "10", targetWeight: "20"), DraftSet(targetReps: "x"),
        ])
        let payload = value.payload(unit: .kg)
        #expect(payload.exercises[0].id == nil)
        #expect(payload.exercises[0].sets[0].id == nil)
        #expect(payload.durationS == .none)
        #expect(payload.exercises[0].sets.map(\.targetReps) == [.number(10), .raw("x")])
        #expect(!problems(value).isEmpty)
    }

    @Test func setsSendNoRestOrNotes() throws {
        let workout = try StrengthDraft(try Self.plan(), unit: .kg).workout(unit: .kg, names: [:])
        let data = try JSONEncoder().encode(workout)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let exercise = try #require((object["exercises"] as? [[String: Any]])?.first)
        #expect(exercise["rest_s"] != nil && exercise["instructions"] != nil)
        for set in exercise["sets"] as? [[String: Any]] ?? [] {
            #expect(set["rest_s"] == nil && set["notes"] == nil)
        }
    }

    @Test func anEditKeepsThePhaseUntilTheGoalChanges() throws {
        let goal = Self.uuid(200)
        let phase = Self.uuid(201)
        var value = StrengthDraft(try Self.plan(goal: goal, phase: phase), unit: .kg)
        #expect(value.details.phaseId == phase)
        #expect(try value.workout(unit: .kg, names: [:]).phaseId == phase)
        value.details.setGoal(goal)
        #expect(value.details.phaseId == phase)
        value.details.setGoal(Self.uuid(202))
        #expect(value.details.phaseId == nil)
        #expect(StrengthDraft.new(on: Self.date).payload(unit: .kg).phaseId == nil)
        #expect(StrengthDraft(try Self.plan(), unit: .kg).payload(unit: .kg).phaseId == nil)
    }

    // MARK: - What the screen does

    @Test func untouchedDurationAndTimeAreNotRounded() throws {
        var value = StrengthDraft(try Self.plan(duration: 100, time: "06:30:00"), unit: .kg)
        #expect(value.details.durationMinutes == "1.7")
        #expect(value.details.time == "06:30")
        #expect(try value.workout(unit: .kg, names: [:]).workout.plannedDurationS == 100)
        value.details.durationMinutes = "2"
        #expect(try value.workout(unit: .kg, names: [:]).workout.plannedDurationS == 120)
        value.details.durationMinutes = ""
        #expect(try value.workout(unit: .kg, names: [:]).workout.plannedDurationS == nil)
    }

    @Test func aNewWorkoutIsTitledByItsType() {
        let value = StrengthDraft.new(on: Self.date)
        #expect(value.details == PlanDetails(title: "Strength", date: Self.date))
        #expect(value.exercises.isEmpty)
        #expect(PlanType.allCases.map(\.label) == ["Strength", "Run", "Bike", "Swim", "Other"])
    }

    @Test func pickedExercisesStartWithTheLibraryRestAndOneBlankSet() throws {
        let library = try decodeFixture(PlanningViewData.self, "planning").exercises
        let bench = try #require(library.first { $0.name == "Bench Press" })
        var value = StrengthDraft.new(on: Self.date)
        value.add([bench, bench])
        #expect(value.exercises.map(\.exerciseId) == [bench.id, bench.id])
        #expect(value.exercises[0].key != value.exercises[1].key)
        #expect(value.exercises[0].restS == "150")
        #expect(value.exercises[0].sets.map(\.targetReps) == [""])
    }

    @Test func anAddedSetCopiesTheLastOneAsANewRow() throws {
        var value = StrengthDraft(try Self.plan(), unit: .kg)
        value.exercises[0].addSet()
        let sets = value.exercises[0].sets
        #expect(sets.count == 3)
        #expect(sets[2].rowId == nil && sets[2].key != sets[1].key)
        let sent = try #require(try exercises(value.workout(unit: .kg, names: [:])).first?.sets.last)
        #expect(sent == InputSet(targetReps: 5, targetWeightKg: 100, targetRpe: 8))
        value.exercises[0].removeSet(sets[0].key)
        #expect(value.exercises[0].sets.map(\.rowId) == [Self.uuid(4), nil])

        var empty = DraftExercise(exerciseId: Self.exerciseId, sets: [])
        empty.addSet()
        #expect(empty.sets.count == 1 && empty.sets[0].targetReps.isEmpty)
    }

    @Test func exercisesMoveAndAreRemoved() {
        var value = StrengthDraft.new(on: Self.date)
        value.exercises = [
            DraftExercise(exerciseId: Self.uuid(1)), DraftExercise(exerciseId: Self.uuid(2)),
        ]
        let first = value.exercises[0].key
        value.moveExercise(first, by: -1)
        #expect(value.exercises.map(\.exerciseId) == [Self.uuid(1), Self.uuid(2)])
        value.moveExercise(first, by: 1)
        #expect(value.exercises.map(\.exerciseId) == [Self.uuid(2), Self.uuid(1)])
        value.moveExercise(first, by: 1)
        #expect(value.exercises.map(\.exerciseId) == [Self.uuid(2), Self.uuid(1)])
        value.removeExercise(first)
        #expect(value.exercises.map(\.exerciseId) == [Self.uuid(2)])
    }

    @Test func restShowsTheLibraryDefaultOr90Seconds() {
        func rest(_ text: String, _ library: Int?) -> Int {
            DraftExercise(exerciseId: Self.exerciseId, restS: text).effectiveRestS(libraryDefault: library)
        }
        #expect(rest("", 180) == 180)
        #expect(rest("", nil) == 90)
        #expect(rest("45", 180) == 45)
        #expect(rest("x", 180) == 0)
        #expect(RestTime.label(90) == "Rest: 01:30")
        #expect(RestTime.label(0) == "Rest: Off")
        #expect(RestTime.label(3600) == "Rest: 1:00:00")
        #expect(RestTime.value(120) == "2:00")
        #expect(RestTime.value(0) == "Off")
        #expect(RestTime.clamp(-15) == 0 && RestTime.clamp(3615) == 3600)
    }

    @Test func typedNumbersReadAsInJavaScript() {
        #expect(PlanNumber.parse("  ") == .none)
        #expect(PlanNumber.parse(" 12.5 ") == .number(12.5))
        #expect(PlanNumber.parse(".5") == .number(0.5))
        #expect(PlanNumber.parse("5.") == .number(5))
        #expect(PlanNumber.parse("1e3") == .number(1000))
        #expect(PlanNumber.parse("0x10") == .number(16))
        for text in ["nan", "inf", "Infinity", "12,5", "1 000", "five", "1e999", "--1"] {
            #expect(PlanNumber.parse(text) == .raw(text), "\(text)")
        }
    }

    @Test func typingStopsAtTheLimitAndKeepsALongerStoredText() {
        #expect(PlanDetails.typed("abcd", over: "abc", limit: 3) == "abc")
        #expect(PlanDetails.typed("ab", over: "abc", limit: 3) == "ab")
        #expect(PlanDetails.typed("abcdef", over: "abcde", limit: 3) == "abcde")
        #expect(PlanDetails.typed("abcd", over: "abcde", limit: 3) == "abcd")
    }

    // MARK: - plan-issues.test.ts (strength)

    @Test func titleAndInstructionsAlsoBelongToTheirFields() {
        var value = StrengthDraft.new(on: Self.date)
        value.details.title = String(repeating: "x", count: 121)
        value.details.instructions = String(repeating: "y", count: 4001)
        let long = problems(value)
        #expect(long.title == "Title must be 120 characters or fewer.")
        #expect(long.instructions == "Instructions must be 4,000 characters or fewer.")
        #expect(long.lines == [long.title, long.instructions])
        value.details.title = "  "
        #expect(problems(value).title == "Enter a title.")
    }

    @Test func rangesNameTheExerciseInTheUsersUnit() {
        let heavy = draft([DraftSet(targetWeight: "1500")])
        #expect(problems(heavy).lines == ["Exercise 1 (Back Squat), set 1: weight must be 0 to 1,000 kg"])
        let pounds = draft([DraftSet(targetWeight: "3000")])
        #expect(problems(pounds, .lb).lines == ["Exercise 1 (Back Squat), set 1: weight must be 0 to 2,204.6 lb"])
        #expect(problems(draft([DraftSet(targetReps: "0", targetRpe: "11")])).lines == [
            "Exercise 1 (Back Squat), set 1: reps must be a whole number from 1 to 1,000",
            "Exercise 1 (Back Squat), set 1: RPE must be between 1 and 10 in steps of 0.5",
        ])
        #expect(problems(draft([DraftSet()], restS: "7200")).lines == [
            "Exercise 1 (Back Squat): rest must be 0 to 60 minutes"
        ])
        var unnamed = draft([DraftSet(targetReps: "0")])
        unnamed.exercises[0].exerciseId = Self.uuid(999)
        #expect(problems(unnamed).lines == ["Exercise 1, set 1: reps must be a whole number from 1 to 1,000"])
        unnamed.exercises.insert(DraftExercise(exerciseId: Self.uuid(999)), at: 0)
        #expect(problems(unnamed).lines.first?.hasPrefix("Exercise 2, set 1:") == true)
    }

    // MARK: - assign-days.test.ts (the day picker)

    @Test func monthCellsFollowTheWeekStart() throws {
        let december = try #require(CalendarDate("2026-12-01"))
        let monday = DaySelection.cells(december, weekStart: .monday)
        #expect(monday.count == 35)
        #expect(monday.prefix(2) == [nil, december])
        #expect(monday.compactMap { $0 }.count == 31)
        let sunday = DaySelection.cells(december, weekStart: .sunday)
        #expect(sunday.prefix(3) == [nil, nil, december])
        #expect(DaySelection.shiftMonth(december, 1) == CalendarDate("2027-01-01"))
        #expect(DaySelection.shiftMonth(try #require(CalendarDate("2026-01-31")), -1) == CalendarDate("2025-12-01"))
    }

    @Test func daysToggleInOrderUpToTheLimit() throws {
        let first = try #require(CalendarDate("2026-12-24"))
        let second = try #require(CalendarDate("2026-12-23"))
        let both = DaySelection.toggle(second, in: DaySelection.toggle(first, in: []).selected)
        #expect(both.selected == [second, first] && both.error == nil)
        #expect(DaySelection.toggle(first, in: both.selected).selected == [second])
        let full = DaySelection.toggle(first, in: [second], limit: 1)
        #expect(full.selected == [second])
        #expect(full.error == "Choose at most 1 days at a time.")
        #expect(DaySelection.toggle(second, in: [second], limit: 1).selected.isEmpty)
        #expect(DaySelection.limit == 60)
        #expect(DaySelection.countLabel(1) == "1 day selected")
        #expect(DaySelection.countLabel(0) == "0 days selected")
    }
}
