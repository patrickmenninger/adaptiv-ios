import Foundation

/// What the app hands to the widget through the App Group (decision A6-4): the week's hours per sport
/// and the profile's timezone, and for the other widgets the goal, the training time per day and the
/// morning. No user, token or single Garmin activity.
public struct WidgetSnapshot: Sendable, Equatable, Codable {
    public static let formatVersion = 1

    public let version: Int
    /// The profile's IANA timezone, which the week's days belong to.
    public let timezone: String
    public let week: WeekSummaryViewData
    /// For the other widgets. Nil until it was read once.
    public let extras: WidgetExtras?

    public init(week: WeekSummaryViewData, timezone: String, extras: WidgetExtras? = nil) {
        version = Self.formatVersion
        self.timezone = timezone
        self.week = week
        self.extras = extras
    }

    /// The profile's week start, which the saved week begins on.
    public var profileWeekStart: WeekStart? { WeekStart(rawValue: week.weekStart.weekday) }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(self)
    }

    /// Nil for a file that cannot be read or has another format version: there is no data then.
    public static func decode(_ data: Data) -> WidgetSnapshot? {
        guard let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data),
            snapshot.version == formatVersion
        else { return nil }
        return snapshot
    }
}

/// What the widget shows at one moment.
public enum WeekWidgetState: Sendable, Equatable {
    case current(WeekWidgetContent)
    /// The saved week is not this week, or that cannot be told: no numbers (decision A6-3).
    case ended
    /// Nothing is saved.
    case empty

    public static func at(_ snapshot: WidgetSnapshot?, now: Date) -> WeekWidgetState {
        guard let snapshot else { return .empty }
        // An unknown timezone gives no date, so old numbers are never shown as this week's.
        guard let today = DateText.today(in: snapshot.timezone, now: now),
            today >= snapshot.week.weekStart, today <= snapshot.week.weekEnd
        else { return .ended }
        return .current(WeekWidgetContent(snapshot.week))
    }

    /// The first moment after the saved week in its timezone; nil for an unknown timezone.
    public static func weekEndInstant(_ snapshot: WidgetSnapshot) -> Date? {
        let day = 86_400
        let midnightUTC = (snapshot.week.weekEnd.epochDays + 1) * day
        // Timezones are less than two days from UTC, so the answer lies between these.
        var before = midnightUTC - 2 * day
        var after = midnightUTC + 2 * day
        // Found with the same rule as `at`, so that the two agree also over a clock change.
        while after - before > 1 {
            let middle = before + (after - before) / 2
            guard
                let date = DateText.today(
                    in: snapshot.timezone, now: Date(timeIntervalSince1970: Double(middle)))
            else { return nil }
            if date > snapshot.week.weekEnd { after = middle } else { before = middle }
        }
        return Date(timeIntervalSince1970: Double(after))
    }

    /// What is written in place of the numbers; nil while they are shown.
    public var message: String? {
        switch self {
        case .current: nil
        case .ended: "Open Adaptiv to see this week."
        case .empty: "Open Adaptiv to fill this widget."
        }
    }

    public var accessibilityText: String {
        switch self {
        case .current(let content): content.accessibilityText
        case .ended, .empty: message ?? ""
        }
    }
}
