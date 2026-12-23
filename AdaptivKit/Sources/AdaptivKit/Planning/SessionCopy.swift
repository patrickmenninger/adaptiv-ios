import Foundation

// Port of `domain/sessions/copy.ts`: what a finished session becomes when it is repeated, here as a
// general workout. It has no day, so the web's date, goal and phase are left out.

public enum SessionCopy {
    public struct Problem: Error, Sendable, Equatable {
        public let message: String
    }

    /// One exercise per logged block, in block order, with what was logged as the targets. A block
    /// without a logged set is left out. A failed attempt (0 reps) keeps its set without a rep target.
    /// - Parameters:
    ///   - title: The plan's; nil for a session without one.
    ///   - plan: The plan as the session used it, for the rest of each exercise.
    ///   - fromGarmin: Nothing was logged here, so the plan is repeated.
    public static func strength(
        title: String?, plan: PlanAt.Workout?, blocks: [SessionBlock], sets: [LoggedSet], fromGarmin: Bool = false
    ) throws(Problem) -> WorkoutDraft {
        var exercises: [InputExercise] = []
        if fromGarmin {
            for exercise in plan?.exercises ?? [] where !exercise.sets.isEmpty {
                try check(sets: exercise.sets.count)
                exercises.append(
                    InputExercise(
                        exerciseId: exercise.exerciseId, restS: exercise.restS,
                        sets: exercise.sets.map { set in
                            InputSet(
                                targetReps: set.reps.flatMap { $0 >= 1 ? $0 : nil }, targetWeightKg: set.weightKg,
                                targetRpe: set.rpe)
                        }))
            }
        } else {
            for block in blocks.sorted(by: { $0.position < $1.position }) {
                let logged = sets.filter { $0.sessionExerciseId == block.id }.sorted { $0.position < $1.position }
                if logged.isEmpty { continue }
                try check(sets: logged.count)
                let planned = plan?.exercises.first { $0.id == block.plannedExerciseId }
                exercises.append(
                    InputExercise(
                        exerciseId: block.exerciseId, restS: planned?.restS,
                        sets: logged.map { set in
                            InputSet(
                                targetReps: set.reps >= 1 ? set.reps : nil, targetWeightKg: set.weightKg,
                                targetRpe: set.rpe)
                        }))
            }
        }
        guard exercises.count <= StrengthDraft.maxExercises else {
            throw Problem(
                message:
                    "This workout has more than \(StrengthDraft.maxExercises) exercises, which a new workout cannot hold."
            )
        }
        return WorkoutDraft(title: title ?? "Strength", content: .strength(exercises))
    }

    private static func check(sets count: Int) throws(Problem) {
        guard count <= StrengthDraft.maxSets else {
            throw Problem(
                message:
                    "This workout has more than \(StrengthDraft.maxSets) sets in one exercise, which a new workout cannot hold."
            )
        }
    }

    /// The steps with their repeats. A sport the app does not know becomes "other".
    /// - Parameter plannedDurationS: The plan's typed time; nil adds up the steps.
    public static func cardio(
        title: String?, sport: String?, steps: [SessionStep], plannedDurationS: Int?
    ) -> WorkoutDraft {
        let sport = sport.flatMap(Sport.init(rawValue:)) ?? .other
        let movements = sport == .other

        // Steps without a position are already in order.
        func children(of parent: String?) -> [SessionStep] {
            steps.enumerated()
                .filter { $0.element.parentStepId == parent }
                .sorted {
                    ($0.element.position ?? $0.offset, $0.offset) < ($1.element.position ?? $1.offset, $1.offset)
                }
                .map(\.element)
        }
        func input(_ step: SessionStep, _ inner: [InputStep]) -> InputStep {
            // All or nothing, as the web app's check of the list.
            let valid = PlanTarget.parse(step.targets).count == step.targets.count
            return InputStep(
                stepType: step.stepType, repeatCount: step.repeatCount, durationS: step.durationS,
                distanceM: step.distanceM, targets: valid ? step.targets : [], notes: step.notes,
                exerciseId: movements ? step.exerciseId : nil, children: inner)
        }

        let tree = children(of: nil).map { step in
            input(step, step.stepType.value == .repeat ? children(of: step.id).map { input($0, []) } : [])
        }
        let title =
            title
            ?? {
                switch sport {
                case .run: "Run"
                case .bike: "Bike"
                case .swim: "Swim"
                case .other: "Cardio"
                }
            }()
        return WorkoutDraft(
            title: title, plannedDurationS: plannedDurationS ?? PlanSaves.total(tree),
            content: .cardio(sport: .known(sport), steps: tree))
    }
}
