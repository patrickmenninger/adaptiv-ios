import Foundation

/// `GET /v1/views/week-summary`: this week's planned and completed time, for the weekly widget.
/// Encodable so that it can be handed to the widget in a file.
public struct WeekSummaryViewData: Sendable, Equatable, Codable {
    public enum SportKey: String, Hashable, Sendable {
        case run, bike, swim, other, lift
    }

    public struct SportTime: Sendable, Equatable, Codable {
        public let sport: ServerValue<SportKey>
        /// Seconds, which may have a fraction.
        public let plannedS: Double
        public let completedS: Double
    }

    /// The first and last day of the week.
    public let weekStart: CalendarDate
    public let weekEnd: CalendarDate
    public let plannedS: Double
    public let completedS: Double
    public let leftS: Double
    /// 0 to 100; nil with nothing planned.
    public let percent: Double?
    public let sports: [SportTime]
    /// Planned workouts without a duration.
    public let untimedPlans: Int
}
