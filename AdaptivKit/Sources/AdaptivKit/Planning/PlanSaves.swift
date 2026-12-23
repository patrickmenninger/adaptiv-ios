import Foundation

/// What a lost answer of a workout save came to. A write is never sent again by itself.
public enum PlanSaves {
    /// The sentence after a create whose answer was lost: there is nothing certain to compare with.
    public static let createUnsure =
        "The workout may have been saved. Check the calendar before trying again."
    public static let reviseUnsure =
        "The changes may have been saved. Check the workout before trying again."
    public static let reviseNotSaved = "The changes were not saved. You can try again."
    public static let reviseOutdated =
        "This workout changed since you opened it. Reload to see the latest version."

    public enum ReviseResult: Sendable, Equatable {
        /// The server holds what was sent.
        case saved
        /// Nothing changed there: saving again is safe.
        case notSaved
        /// It changed, but not to this.
        case outdated
    }

    /// Judged by the workout as read again.
    public static func revise(
        _ sent: ScheduledWorkout, expectedRevision: Int, stored: WorkoutPlan
    ) -> ReviseResult {
        if holds(stored, sent) { return .saved }
        return stored.revision == expectedRevision ? .notSaved : .outdated
    }

    /// Whether the stored plan is what a strength save asked for. New rows have ids the app does not know.
    static func holds(_ plan: WorkoutPlan, _ sent: ScheduledWorkout) -> Bool {
        guard case .strength(let exercises) = sent.workout.content else { return false }
        func text(_ value: String?) -> String? {
            value.map(jsTrim).flatMap { $0.isEmpty ? nil : $0 }
        }
        func same(_ lhs: Double?, _ rhs: Double?) -> Bool {
            switch (lhs, rhs) {
            case (nil, nil): true
            case (let lhs?, let rhs?): abs(lhs - rhs) < 0.005
            default: false
            }
        }
        guard jsTrim(plan.title) == jsTrim(sent.workout.title),
            text(plan.instructions) == text(sent.workout.instructions),
            plan.plannedDurationS == sent.workout.plannedDurationS,
            plan.scheduledDate == sent.scheduledDate,
            plan.scheduledTime.flatMap({ InputTime($0) }) == sent.scheduledTime,
            plan.goalId == sent.goalId, plan.phaseId == sent.phaseId,
            plan.plannedExercises.count == exercises.count
        else { return false }

        let stored = plan.plannedExercises.sorted { $0.position < $1.position }
        return zip(stored, exercises).allSatisfy { row, exercise in
            guard exercise.id == nil || exercise.id == row.id, row.exerciseId == exercise.exerciseId,
                row.restS == exercise.restS, text(row.instructions) == text(exercise.instructions),
                row.plannedSets.count == exercise.sets.count
            else { return false }
            return zip(row.plannedSets.sorted { $0.position < $1.position }, exercise.sets).allSatisfy { row, set in
                (set.id == nil || set.id == row.id) && row.targetReps == set.targetReps
                    && row.targetRepsMax == set.targetRepsMax && same(row.targetWeightKg, set.targetWeightKg)
                    && same(row.targetRpe, set.targetRpe)
            }
        }
    }
}
