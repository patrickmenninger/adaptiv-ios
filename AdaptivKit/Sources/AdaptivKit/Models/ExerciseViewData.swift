import Foundation

/// The heaviest set of the latest session that logged an exercise.
public struct LastSet: Sendable, Equatable, Decodable {
    public let reps: Int
    /// Nil: body weight.
    public let weightKg: Double?
    public let date: CalendarDate

    private enum CodingKeys: String, CodingKey {
        case reps, date
        case weightKg = "weight_kg"
    }

    /// "80 kg × 6", or "12 reps" with body weight.
    public func text(_ unit: WeightUnit) -> String {
        guard let weightKg else { return "\(reps) \(reps == 1 ? "rep" : "reps")" }
        return "\(UnitFormat.formatWeight(weightKg, unit)) × \(reps)"
    }
}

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
    /// Only in the list. Nil: never logged, or it could not be read.
    public let last: LastSet?

    private enum CodingKeys: String, CodingKey {
        case id, name, category, equipment, instructions, archived, fromCatalog, last
        case defaultRestS = "default_rest_s"
        case primaryMuscles = "primary_muscles"
        case secondaryMuscles = "secondary_muscles"
    }
}

/// `GET /v1/views/exercises` (`ExercisesView` in api.md), by name.
///
/// Not a `CacheableView` (decision A4-4).
public struct ExercisesViewData: Sendable, Equatable, Decodable {
    /// What weights are shown in. Nil when the profile could not be read; then there is no `last` either.
    public let unit: WeightUnit?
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
