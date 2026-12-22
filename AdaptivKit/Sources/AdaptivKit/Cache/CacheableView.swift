import Foundation

/// The date a view calls "today", and the timezone that date belongs to.
public struct DayStamp: Sendable, Equatable {
    public let today: CalendarDate
    public let timezone: String

    public init(today: CalendarDate, timezone: String) {
        self.today = today
        self.timezone = timezone
    }
}

/// A view that may be written to the device.
///
/// Rule P34-2 (adaptiv architecture.md §6.8): **Garmin activity data is never written to the device.**
/// Do not conform `/home/garmin-review`, `/history/garmin`, `/recovery/garmin`, `/activities`,
/// `/activities/:id`, the `activity` and `samples` of a session, `linkedActivity`, or `/calendar`
/// answers that carry Garmin activity values. Health metrics (sleep, HRV, resting heart rate, Body
/// Battery) may be stored. `ViewCache` only accepts types that conform here, so an activity view
/// cannot be stored by mistake.
///
/// No history, activity, exercise, record or session view is stored either (decision A4-4): `/history`,
/// `/history/garmin`, `/activities`, `/activities/:id`, `/exercises`, `/exercises/:id`, `/records` and
/// `/sessions/:id`.
public protocol CacheableView: APIView, Equatable {
    /// A fixed file name of letters only.
    static var cacheKey: String { get }
    /// For this long after saving, a cached copy is shown without fetching.
    static var freshness: TimeInterval { get }
    /// For views about "today" (rule P37-1); nil for the others.
    var dayStamp: DayStamp? { get }
}

extension CacheableView {
    public var dayStamp: DayStamp? { nil }
}

extension HomeViewData: CacheableView {
    public static var cacheKey: String { "home" }
    /// The web app's fresh time for Home (rule P34-3).
    public static var freshness: TimeInterval { 15 * 60 }
    public var dayStamp: DayStamp? { DayStamp(today: today, timezone: timezone) }
}

extension SettingsViewData: CacheableView {
    public static var cacheKey: String { "settings" }
    /// The web app does not cache Settings. It changes rarely, so it follows Home.
    public static var freshness: TimeInterval { 15 * 60 }
}
