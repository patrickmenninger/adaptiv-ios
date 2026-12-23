import Foundation

/// `GET /v1/views/settings/weight`: MyNetDiary weigh-ins of the last month.
public struct WeightViewData: Sendable, Equatable, Decodable {
    public let timezone: String
    /// What to display; `kg` is kilograms whatever this says. An unknown unit fails the decode.
    public let unit: WeightUnit
    public let today: CalendarDate
    public let from: CalendarDate
    public let to: CalendarDate
    /// One per day with a weigh-in, newest first. A day without one is absent.
    public let entries: [LatestWeight.Entry]
    public let latest: LatestWeight.Entry?
    /// The last successful MyNetDiary read; nil if there was none.
    public let lastSuccessAt: Instant?
}
