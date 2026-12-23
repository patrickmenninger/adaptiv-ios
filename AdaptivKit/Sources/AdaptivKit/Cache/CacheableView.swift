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
/// Of Recovery, goals and the coach (decision A5-2) only the three tab views are stored: `/recovery`,
/// `/goals` and `/coach`. `/recovery/garmin`, every goal, plan, report and proposal page and coach
/// memory are kept in memory only.
///
/// No history, activity, exercise, record or session view is stored either (decision A4-4): `/history`,
/// `/history/garmin`, `/activities`, `/activities/:id`, `/exercises`, `/exercises/:id`, `/records` and
/// `/sessions/:id`.
///
/// Of Settings (A6) only `/settings` is stored: `/settings/weight`, `/integrations`, `/export` and
/// `/week-summary` are kept in memory only, and an exported CSV or a new coach token is never a view.
public protocol CacheableView: APIView, Equatable {
    /// A fixed file name of letters only. A `ViewVariant` adds a suffix to it.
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

/// One of several answers a view has, told apart by its query. Each is stored under its own name, so
/// that one is never shown for another.
public struct ViewVariant<View: CacheableView>: Sendable, Equatable {
    /// Letters and digits only.
    let name: String
    let query: [URLQueryItem]
}

extension ViewVariant where View == RecoveryViewData {
    public static func range(_ range: RecoveryRange) -> Self {
        Self(name: String(range.rawValue), query: ViewRequest<RecoveryViewData>.recovery(range).query)
    }
}

// The web app's fresh times (`VIEW_POLICY`). Recovery, goals and the coach have no `dayStamp`: their
// answers do not hold both a `today` and a timezone, and the web app treats them the same way.

extension RecoveryViewData: CacheableView {
    public static var cacheKey: String { "recovery" }
    public static var freshness: TimeInterval { 10 * 60 }
}

extension GoalsViewData: CacheableView {
    public static var cacheKey: String { "goals" }
    public static var freshness: TimeInterval { 60 * 60 }
}

extension CoachViewData: CacheableView {
    public static var cacheKey: String { "coach" }
    public static var freshness: TimeInterval { 60 * 60 }
}

extension SettingsViewData: CacheableView {
    public static var cacheKey: String { "settings" }
    /// The web app does not cache Settings. It changes rarely, so it follows Home.
    public static var freshness: TimeInterval { 15 * 60 }
}
