import Foundation

/// `GET /v1/views/home/garmin-review` (`GarminReviewView` in api.md): Garmin activities waiting for a
/// decision.
///
/// Garmin activity data, so never a `CacheableView` (rule P34-2).
public struct GarminReviewViewData: Sendable, Equatable, Decodable {
    public struct Item: Sendable, Equatable, Identifiable, Decodable {
        public struct Suggestion: Sendable, Equatable, Identifiable, Decodable {
            public enum Kind: String, Hashable, Sendable {
                case plan, session
            }

            public let kind: ServerValue<Kind>
            public let id: UUID
            public let title: String
        }

        /// The activity.
        public let id: UUID
        /// Garmin's type key.
        public let sport: String?
        public let startTime: Instant
        public let localDate: CalendarDate
        public let distanceM: Double?
        public let durationS: Double?
        public let avgHrBpm: Double?
        public let suggestion: Suggestion?
        /// Planned workouts it may complete.
        public let completeOptions: [ReviewOption]
        /// Planned workouts that day it may replace.
        public let replaceOptions: [ReviewOption]
    }

    public let today: CalendarDate
    public let timezone: String
    public let items: [Item]
}

public struct ReviewOption: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let title: String
    public let kind: ServerValue<WorkoutKind>
    public let sport: ServerValue<Sport>?
    public let time: TimeOfDay?
}
