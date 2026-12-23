import Foundation

// The web app's Weight page and the Weight row of Settings.

public enum WeightText {
    public static let title = "Weight"
    public static let subtitle = "From MyNetDiary, the last month."
    public static let latestCaption = "Latest weight · From MyNetDiary"
    public static let chartTitle = "Weight per day"
    public static let recentTitle = "Recent weigh-ins"
    public static let emptyTitle = "No weight from MyNetDiary yet."
    public static let emptyHint = "Weight is read once a week with the weekly review."
    public static let loadFailed = "Could not load weight. Try again shortly."

    /// "<latest> · <date>" for the Settings row.
    public static func rowMeta(_ weight: LatestWeight, unit: WeightUnit) -> String {
        if weight.state.value == .unavailable { return "Weight unavailable" }
        guard let latest = weight.latest else { return "No weight yet" }
        return "\(UnitFormat.formatWeight(latest.kg, unit)) · "
            + DateText.formatCalendarDate(latest.date.description)
    }
}

/// The month of weigh-ins as the page shows it.
public struct WeightMonth: Sendable, Equatable {
    public struct Entry: Sendable, Equatable, Identifiable {
        public let date: CalendarDate
        /// In the profile unit, "77.3 kg".
        public let display: String

        public var id: CalendarDate { date }
        /// "Wed 23 Dec"
        public var shortDate: String { DateText.formatCalendarDate(date.description, style: .weekday) }
        /// "Wed, 23 Dec 2026"
        public var longDate: String { DateText.formatCalendarDate(date.description, style: .weekdayYear) }
    }

    /// One point per calendar day from the server's `from` to `to`. A day without a weigh-in has no
    /// value, so the line is not joined across it.
    public let chart: RecoveryTrend
    /// Newest first.
    public let recent: [Entry]
    public let updated: String

    public var latest: Entry? { recent.first }

    public init(_ view: WeightViewData, now: Date = Date()) {
        var byDate: [CalendarDate: Double] = [:]
        // The last one of a day wins; a day outside the window is left out.
        for entry in view.entries where entry.kg.isFinite && entry.date >= view.from && entry.date <= view.to {
            byDate[entry.date] = entry.kg
        }
        let days = byDate.map { (date: $0.key, value: Optional(UnitFormat.fromKg($0.value, view.unit))) }
        chart = RecoveryTrend(
            id: "weight", title: WeightText.chartTitle, unit: view.unit.rawValue, decimals: 1,
            points: RecoverySeries.daily(days, from: view.from, to: view.to))
        recent = byDate.keys.sorted(by: >).compactMap { date in
            byDate[date].map { Entry(date: date, display: UnitFormat.formatWeight($0, view.unit)) }
        }
        updated = "Updated weekly · " + Self.lastRead(view, now: now)
    }

    private static func lastRead(_ view: WeightViewData, now: Date) -> String {
        guard let read = view.lastSuccessAt?.date else { return "Not read yet" }
        if let text = DateText.formatDateTime(read, timeZone: view.timezone, now: now) {
            return "last read \(text)"
        }
        // A timezone this device does not know: UTC, and say so.
        return "last read \(CoachTokenText.date(Instant(read)))"
    }
}
