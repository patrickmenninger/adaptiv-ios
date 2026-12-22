import Foundation

/// A library exercise as the exercise screens show it (`ExerciseView` in api.md).
public struct ExerciseItem: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let name: String
    public let category: ServerValue<ExerciseCategory>
    public let equipment: String?
    public let defaultRestS: Int?
    public let instructions: String?
    public let archived: Bool
    public let fromCatalog: Bool
    /// Nil: unknown.
    public let primaryMuscles: [ServerValue<Muscle>]?
    public let secondaryMuscles: [ServerValue<Muscle>]?

    private enum CodingKeys: String, CodingKey {
        case id, name, category, equipment, instructions, archived, fromCatalog
        case defaultRestS = "default_rest_s"
        case primaryMuscles = "primary_muscles"
        case secondaryMuscles = "secondary_muscles"
    }
}

/// `GET /v1/views/exercises` (`ExercisesView` in api.md), by name.
///
/// Not a `CacheableView` (decision A4-4).
public struct ExercisesViewData: Sendable, Equatable, Decodable {
    public let exercises: [ExerciseItem]
}

/// `GET /v1/views/exercises/:id` (`ExerciseDetailView` in api.md).
///
/// Not a `CacheableView` (decision A4-4).
public struct ExerciseDetailViewData: Sendable, Equatable, Decodable {
    /// A finished session that logged the exercise.
    public struct Entry: Sendable, Equatable, Identifiable, Decodable {
        public let sessionId: UUID
        public let startedAt: Instant
        public let title: String
        public let status: ServerValue<SessionStatus>
        public let sets: [PlainSet]
        /// The heaviest; nil if no set has a weight.
        public let topSet: PlainSet?
        public let notes: [String]

        public var id: UUID { sessionId }
    }

    public let exercise: ExerciseItem
    public let unit: WeightUnit
    public let timezone: String
    /// Newest first, one page.
    public let history: [Entry]
    public let nextCursor: String?
    /// All-time bests; nil: could not be read.
    public let records: [StrengthBest]?
}
