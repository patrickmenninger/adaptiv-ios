import Foundation

/// What a lost answer of a general workout's write came to. A write is never sent again by itself:
/// the general workout is read again, or the sentence says where to look.
public enum TemplateSaves {
    public static let createUnsure =
        "The workout may have been saved. Check your workouts before trying again."
    public static let updateUnsure =
        "The changes may have been saved. Check the workout before trying again."
    public static let updateNotSaved = "The changes were not saved. You can try again."
    public static let updateOutdated =
        "This workout changed since you opened it. Reload to see the latest version."
    public static let archiveUnsure = "The workout may have been archived. Reload it before trying again."
    public static let archiveNotDone = "The workout was not archived. You can try again."
    public static let restoreUnsure = "The workout may have been restored. Reload it before trying again."
    public static let restoreNotDone = "The workout was not restored. You can try again."
    public static let assignUnsure =
        "The workouts may have been added. Check the calendar before trying again."

    public enum UpdateResult: Sendable, Equatable {
        /// The server holds what was sent.
        case saved
        /// Nothing changed there: saving again is safe.
        case notSaved
        /// It changed, but not to this.
        case outdated
    }

    /// Judged by the general workout as read again.
    /// - Parameter loadedAt: When the version that was edited had last changed.
    public static func update(
        _ sent: WorkoutDraft, loadedAt: Instant, stored: TemplateDetailViewData.Template
    ) -> UpdateResult {
        if holds(stored.payload, sent) { return .saved }
        return stored.updatedAt == loadedAt ? .notSaved : .outdated
    }

    /// Whether what is stored is what a save asked for.
    static func holds(_ stored: WorkoutDraft, _ sent: WorkoutDraft) -> Bool {
        normal(stored) == normal(sent)
    }

    /// Without what the server changes on the way in: row ids, spaces around texts, the steps' total
    /// as the planned time, and weights past two decimals.
    private static func normal(_ workout: WorkoutDraft) -> WorkoutDraft {
        var result = workout
        result.title = jsTrim(workout.title)
        result.instructions = PlanSaves.text(workout.instructions)
        switch workout.content {
        case .strength(let exercises):
            result.content = .strength(
                exercises.map { exercise in
                    InputExercise(
                        exerciseId: exercise.exerciseId, restS: exercise.restS,
                        instructions: PlanSaves.text(exercise.instructions),
                        sets: exercise.sets.map { set in
                            InputSet(
                                targetReps: set.targetReps, targetRepsMax: set.targetRepsMax,
                                targetWeightKg: rounded(set.targetWeightKg), targetRpe: set.targetRpe)
                        })
                })
        case .cardio(let sport, let steps):
            result.plannedDurationS = workout.plannedDurationS ?? PlanSaves.total(steps)
            result.content = .cardio(sport: sport, steps: steps.map(normal))
        }
        return result
    }

    private static func normal(_ step: InputStep) -> InputStep {
        InputStep(
            stepType: step.stepType, repeatCount: step.isRepeat ? step.repeatCount : nil,
            durationS: step.isRepeat ? nil : step.durationS,
            distanceM: step.isRepeat ? nil : rounded(step.distanceM),
            targets: step.targets, notes: PlanSaves.text(step.notes),
            exerciseId: step.isRepeat ? nil : step.exerciseId,
            children: step.isRepeat ? step.children.map(normal) : [])
    }

    private static func rounded(_ value: Double?) -> Double? {
        value.map { ($0 * 100).rounded() / 100 }
    }
}
