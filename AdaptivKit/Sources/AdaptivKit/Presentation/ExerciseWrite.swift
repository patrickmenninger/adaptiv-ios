import Foundation

/// Every write the exercise screens make.
public enum ExerciseWrite: Sendable, Equatable {
    case create(ExerciseBody)
    case update(UUID, ExerciseBody)
    case archive(UUID)
    case restore(UUID)

    /// For a write that got no answer: the exercise in the library that shows what was asked for, or nil.
    /// - Parameter library: Read after the write, archived exercises included.
    public func savedId(in library: [ExerciseItem]) -> UUID? {
        library.first { exercise in
            switch self {
            case .create(let body): !exercise.archived && Self.matches(exercise, body)
            case .update(let id, let body): exercise.id == id && Self.matches(exercise, body)
            case .archive(let id): exercise.id == id && exercise.archived
            case .restore(let id): exercise.id == id && !exercise.archived
            }
        }?.id
    }

    /// Every field that was sent. The server stores an empty muscle list as null, and no order matters.
    private static func matches(_ exercise: ExerciseItem, _ body: ExerciseBody) -> Bool {
        exercise.name == body.name
            && exercise.category == body.category
            && exercise.equipment == body.equipment
            && exercise.defaultRestS == body.defaultRestS
            && exercise.instructions == body.instructions
            && Set(exercise.primaryMuscles ?? []) == Set(body.primaryMuscles ?? [])
            && Set(exercise.secondaryMuscles ?? []) == Set(body.secondaryMuscles ?? [])
    }
}
