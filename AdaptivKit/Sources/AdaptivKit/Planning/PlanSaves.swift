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

    /// Whether the stored plan is what a save asked for. New rows have ids the app does not know.
    static func holds(_ plan: WorkoutPlan, _ sent: ScheduledWorkout) -> Bool {
        // The server adds up the steps of a cardio workout that names no duration.
        let duration: Int? =
            switch sent.workout.content {
            case .strength: sent.workout.plannedDurationS
            case .cardio(_, let steps): sent.workout.plannedDurationS ?? total(steps)
            }
        guard jsTrim(plan.title) == jsTrim(sent.workout.title),
            text(plan.instructions) == text(sent.workout.instructions),
            plan.plannedDurationS == duration,
            plan.scheduledDate == sent.scheduledDate,
            plan.scheduledTime.flatMap({ InputTime($0) }) == sent.scheduledTime,
            plan.goalId == sent.goalId, plan.phaseId == sent.phaseId
        else { return false }

        switch sent.workout.content {
        case .strength(let exercises):
            return plan.kind.value == .strength && holds(plan.plannedExercises, exercises)
        case .cardio(let sport, let steps):
            return plan.kind.value == .cardio && plan.sport == sport
                && holds(plan.plannedCardioSteps, under: nil, steps)
        }
    }

    private static func text(_ value: String?) -> String? {
        value.map(jsTrim).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func same(_ lhs: Double?, _ rhs: Double?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case (let lhs?, let rhs?): abs(lhs - rhs) < 0.005
        default: false
        }
    }

    private static func holds(_ plan: [PlannedExercise], _ exercises: [InputExercise]) -> Bool {
        guard plan.count == exercises.count else { return false }
        let stored = plan.sorted { $0.position < $1.position }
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

    /// The stored steps arrive in any order: those of one parent are compared by position.
    private static func holds(_ rows: [CardioStep], under parent: UUID?, _ steps: [InputStep]) -> Bool {
        let stored = rows.filter { $0.parentStepId == parent }.sorted { $0.position < $1.position }
        guard stored.count == steps.count else { return false }
        return zip(stored, steps).allSatisfy { row, step in
            guard step.id == nil || step.id == row.id, row.stepType == step.stepType,
                text(row.notes) == text(step.notes), row.targets.count == step.targets.count,
                zip(row.targets, step.targets).allSatisfy({ row, target in
                    row.metric == target.metric && same(row.low, target.low) && same(row.high, target.high)
                })
            else { return false }
            if step.isRepeat {
                return row.repeatCount == step.repeatCount && holds(rows, under: row.id, step.children)
            }
            return row.durationS == step.durationS && same(row.distanceM, step.distanceM)
                && row.exerciseId == step.exerciseId && !rows.contains { $0.parentStepId == row.id }
        }
    }

    /// The server's sum of the steps: nil as soon as one step has no time.
    private static func total(_ steps: [InputStep]) -> Int? {
        if steps.isEmpty { return nil }
        var sum = 0
        for step in steps {
            if step.isRepeat {
                guard let inner = total(step.children), let count = step.repeatCount else { return nil }
                sum += inner * count
            } else {
                guard let seconds = step.durationS else { return nil }
                sum += seconds
            }
        }
        return sum
    }
}
