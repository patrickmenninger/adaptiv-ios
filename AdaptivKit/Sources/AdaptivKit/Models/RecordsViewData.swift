import Foundation

/// `GET /v1/views/records` (`RecordsView` in api.md). Calculated by Adaptiv, not Garmin's records.
///
/// Holds values from Garmin activities, so never a `CacheableView` (rule P34-2, decision A4-4).
public struct RecordsViewData: Sendable, Equatable, Decodable {
    public struct Cardio: Sendable, Equatable, Decodable {
        public let key: ServerValue<EffortKey>
        /// Seconds, or watts for `bike_power_*`.
        public let value: Double
        /// Nil for a result entered by hand.
        public let activityId: UUID?
        public let sessionId: UUID?
        public let startedAt: Instant
    }

    public struct Exercise: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let name: String
        /// Nil from an older API, too.
        public let equipment: String?
        public let bests: [StrengthBest]
    }

    public let timezone: String
    public let weightUnit: WeightUnit
    /// Garmin activities count from here; nil without a Garmin connection.
    public let recordsSince: Instant?
    public let cardio: [Cardio]
    /// By exercise name.
    public let strength: [Exercise]
}
