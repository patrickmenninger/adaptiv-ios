import Foundation
import Testing

@testable import AdaptivKit

/// What a save whose answer was lost came to, judged by the workout as read again.
struct PlanSavesTests {
    private func plan(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> WorkoutPlan {
        let data = try edited("workout-strength") { view in edit(&view, "workout", change) }
        return try decoded(WorkoutViewData.self, from: data).workout
    }

    private func sent(_ change: (inout StrengthDraft) -> Void = { _ in }) throws -> ScheduledWorkout {
        var draft = StrengthDraft(try plan(), unit: .lb)
        change(&draft)
        return try draft.workout(unit: .lb, names: [:])
    }

    private func result(_ sent: ScheduledWorkout, _ stored: WorkoutPlan) -> PlanSaves.ReviseResult {
        PlanSaves.revise(sent, expectedRevision: 1, stored: stored)
    }

    @Test func savedWhenTheServerHoldsWhatWasSent() throws {
        let workout = try sent { $0.details.title = " Upper, heavy " }
        let stored = try plan {
            $0["title"] = "Upper, heavy"
            $0["revision"] = 2
        }
        #expect(result(workout, stored) == .saved)
        #expect(result(try sent(), try plan()) == .saved)
    }

    @Test func aNewSetIsRecognisedWithoutKnowingItsId() throws {
        let workout = try sent { $0.exercises[0].addSet() }
        let stored = try plan { workout in
            editFirst(&workout, "planned_exercises") { exercise in
                var sets = exercise["planned_sets"] as? [[String: Any]] ?? []
                var copy = sets[sets.count - 1]
                copy["id"] = "00000000-0000-4000-8000-00000000aaaa"
                copy["position"] = sets.count
                sets.append(copy)
                exercise["planned_sets"] = sets
            }
            workout["revision"] = 2
        }
        #expect(result(workout, stored) == .saved)
    }

    @Test func notSavedOrOutdatedOtherwise() throws {
        let workout = try sent { $0.exercises[0].sets[0].targetReps = "7" }
        #expect(result(workout, try plan()) == .notSaved)
        #expect(result(workout, try plan { $0["revision"] = 2 }) == .outdated)
        // Each part of the workout counts.
        let changes: [(inout StrengthDraft) -> Void] = [
            { $0.details.title = "Other" }, { $0.details.instructions = "" }, { $0.details.time = "" },
            { $0.details.durationMinutes = "" }, { $0.details.setGoal(nil) },
            { $0.details.date = CalendarDate("2026-12-30") ?? $0.details.date },
            { $0.exercises[0].restS = "10" }, { $0.exercises[0].instructions = "slow" },
            { $0.exercises[0].sets[0].targetWeight = "1" }, { $0.exercises[0].sets[0].targetRpe = "" },
            { $0.exercises.removeLast() }, { $0.exercises.swapAt(0, 1) },
        ]
        for (index, change) in changes.enumerated() {
            #expect(result(try sent(change), try plan()) == .notSaved, "change \(index)")
        }
    }
}

/// The same judgement for a cardio edit.
struct CardioPlanSavesTests {
    private let units = Units(weight: .kg, distance: .km, pace: .km)

    private func plan(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> WorkoutPlan {
        let data = try edited("workout-cardio") { view in edit(&view, "workout", change) }
        return try decoded(WorkoutViewData.self, from: data).workout
    }

    private func sent(_ change: (inout CardioDraft) -> Void = { _ in }) throws -> ScheduledWorkout {
        var draft = CardioDraft(try plan(), units: units)
        change(&draft)
        return try draft.workout(units: units, names: [:])
    }

    private func result(_ sent: ScheduledWorkout, _ stored: WorkoutPlan) -> PlanSaves.ReviseResult {
        PlanSaves.revise(sent, expectedRevision: 1, stored: stored)
    }

    @Test func savedWhenTheServerHoldsWhatWasSent() throws {
        #expect(result(try sent(), try plan()) == .saved)
        let renamed = try sent { $0.details.title = " Hills " }
        #expect(
            result(renamed, try plan {
                $0["title"] = "Hills"
                $0["revision"] = 2
            }) == .saved)
    }

    @Test func aBlankDurationIsTheSumOfTheSteps() throws {
        // Every step timed: the server stores the sum when none is sent.
        let workout = try sent { draft in
            draft.details.durationMinutes = ""
            for index in draft.steps.indices {
                draft.steps[index].duration = draft.steps[index].isRepeat ? "" : "1:00"
                for child in draft.steps[index].children.indices {
                    draft.steps[index].children[child].duration = "1:00"
                }
            }
        }
        #expect(workout.workout.plannedDurationS == nil)
        let stored = try plan {
            $0["planned_duration_s"] = 14 * 60
            $0["revision"] = 2
            editEach(&$0, "planned_cardio_steps") { step in
                if step["step_type"] as? String != "repeat" { step["duration_s"] = 60 }
            }
        }
        #expect(result(workout, stored) == .saved)
    }

    @Test func aNewStepIsRecognisedWithoutKnowingItsId() throws {
        let workout = try sent { $0.steps.append(DraftStep(duration: "5:00")) }
        let stored = try plan {
            var steps = $0["planned_cardio_steps"] as? [[String: Any]] ?? []
            var added = steps[0]
            added["id"] = "00000000-0000-4000-8000-00000000aaaa"
            added["position"] = 3
            added["step_type"] = "active"
            added["duration_s"] = 300
            added["distance_m"] = NSNull()
            added["notes"] = NSNull()
            added["targets"] = [Any]()
            steps.append(added)
            $0["planned_cardio_steps"] = steps
            $0["revision"] = 2
        }
        #expect(result(workout, stored) == .saved)
    }

    @Test func notSavedOrOutdatedOtherwise() throws {
        let changed = try sent { $0.steps[0].distance = "3" }
        #expect(result(changed, try plan()) == .notSaved)
        #expect(result(changed, try plan { $0["revision"] = 2 }) == .outdated)
        let changes: [(inout CardioDraft) -> Void] = [
            { $0.setSport(.bike, unit: .km) }, { $0.details.durationMinutes = "50" },
            { $0.steps[0].notes = "" }, { $0.steps[0].targets[0].high = "3" }, { $0.steps[0].targets = [] },
            { $0.steps[1].repeatCount = "5" }, { $0.steps[1].children[0].duration = "3:00" },
            { $0.steps[1].children.removeLast() }, { $0.steps.swapAt(0, 2) },
            { $0.steps[0].stepType = .known(.active) },
        ]
        for (index, change) in changes.enumerated() {
            #expect(result(try sent(change), try plan()) == .notSaved, "change \(index)")
        }
    }
}
