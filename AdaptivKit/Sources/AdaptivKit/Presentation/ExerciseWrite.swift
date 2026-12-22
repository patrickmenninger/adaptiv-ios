import Foundation

/// Every write the exercise screens make.
public enum ExerciseWrite: Sendable, Equatable {
    case create(ExerciseBody)
    case update(UUID, ExerciseBody)
    case archive(UUID)
    case restore(UUID)

    /// Whether the library shows what was asked for, for a write that got no answer.
    /// - Parameter library: Read after the write, archived exercises included.
    public func tookEffect(in library: [ExerciseItem]) -> Bool {
        switch self {
        case .create(let body):
            library.contains { !$0.archived && Self.matches($0, body) }
        case .update(let id, let body):
            library.contains { $0.id == id && Self.matches($0, body) }
        case .archive(let id):
            library.contains { $0.id == id && $0.archived }
        case .restore(let id):
            library.contains { $0.id == id && !$0.archived }
        }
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
