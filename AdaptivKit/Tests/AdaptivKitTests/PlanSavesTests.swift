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
