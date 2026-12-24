import Foundation

/// The formatters of Recovery. Ports of `domain/recovery/{series,card,tide}.ts`; the rest is Home's.
public enum RecoveryText {
    /// "W", "M", "3M" for 7, 30 and 90 days.
    public static func rangeLabel(_ range: RecoveryRange) -> String {
        switch range {
        case .week: "W"
        case .month: "M"
        case .quarter: "3M"
        }
    }

    // MARK: - Dates

    /// "Thu, Oct 22", or "Oct 22" without the weekday. A calendar date is never shifted.
    public static func day(_ date: CalendarDate, withWeekday: Bool = true) -> String {
        let text = HomeText.recoveryDay(date)
        return withWeekday ? "\(DateText.weekdays[date.weekday]), \(text)" : text
    }

    static func previousDay(_ date: CalendarDate) -> CalendarDate? {
        try? CalendarMath.addDays(date, -1)
    }

    /// The calendar date of a moment at a fixed UTC offset.
    static func localDate(_ instant: Instant, offsetMinutes: Int) -> CalendarDate? {
        let clock = CivilTime.wallClock(
            secondsSinceEpoch: instant.date.timeIntervalSince1970 + Double(offsetMinutes) * 60)
        let day = CivilTime.date(epochDays: clock.epochDays)
        return CalendarDate(year: day.year, month: day.month, day: day.day)
    }

    /// "Night of Mon 7 → Tue 8 Dec"; "Night ending Tue 8 Dec" when Garmin gave no start or offset.
    public static func nightRange(wakeDate: CalendarDate, start: Instant?, startOffsetMinutes: Int?) -> String {
        let wake = HomeText.dayMonth(wakeDate, withWeekday: true)
        guard let start, let startOffsetMinutes,
            let began = localDate(start, offsetMinutes: startOffsetMinutes), began <= wakeDate
        else { return "Night ending \(wake)" }
        if began == wakeDate { return "Night of \(wake)" }
        // The month is written once when both dates share it.
        let from =
            began.year == wakeDate.year && began.month == wakeDate.month
            ? "\(DateText.weekdays[began.weekday]) \(began.day)"
            : HomeText.dayMonth(began, withWeekday: true)
        return "Night of \(from) → \(wake)"
    }

    // MARK: - Times and durations

    /// Wall-clock "6:30 AM" of a moment at a fixed UTC offset.
    public static func localClock(_ instant: Instant, offsetMinutes: Int) -> String {
        let clock = CivilTime.wallClock(
            secondsSinceEpoch: instant.date.timeIntervalSince1970 + Double(offsetMinutes) * 60)
        return TimeFormat.split12(hour: clock.hour, minute: clock.minute).text
    }

    /// "6h 48m" or "38m"; a dash when missing.
    public static func hoursMinutes(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite else { return "—" }
        return HomeText.hoursMinutes(seconds)
    }

    /// Hours and minutes as "1:22"; a dash when missing.
    public static func stageHoursMinutes(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "—" }
        let minutes = Int(JSNumber.round(seconds / 60))
        return "\(minutes / 60):\(CivilTime.pad(minutes % 60, 2))"
    }

    // MARK: - Numbers and words

    /// `Math.round`, written out.
    public static func rounded(_ value: Double) -> String {
        JSNumber.string(JSNumber.round(value))
    }

    /// `value.toFixed(decimals)` for 0 or 1 decimals.
    public static func fixed(_ value: Double, decimals: Int) -> String {
        decimals == 0 ? String(format: "%.0f", value.rounded()) : JSNumber.fixed1(value)
    }

    /// A Garmin word such as "NO_STATUS" as "No status"; nil for no word.
    public static func prettyEnum(_ word: String?) -> String? {
        guard let word else { return nil }
        let text = jsTrim(word).replacingOccurrences(of: "_", with: " ").lowercased()
        return text.isEmpty ? nil : text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Percent against the day before, calculated. Nil with a missing value or a previous 0.
    public static func dayOverDay(_ current: Double?, _ previous: Double?) -> Double? {
        guard let current, let previous, previous != 0, current.isFinite, previous.isFinite else { return nil }
        return (current - previous) / abs(previous) * 100
    }

    public struct Change: Sendable, Equatable {
        /// "▲ 12%", "▼ 5%" or "0%".
        public let text: String
        public let spoken: String

        public init(text: String, spoken: String) {
            self.text = text
            self.spoken = spoken
        }

        /// The note beside a value.
        public var note: String { "(\(text) vs previous day, calculated)" }
    }

    public static func change(_ percent: Double) -> Change {
        let rounded = JSNumber.round(percent)
        if rounded == 0 { return Change(text: "0%", spoken: "no change from the previous day (calculated)") }
        let size = JSNumber.string(abs(rounded))
        return Change(
            text: "\(rounded > 0 ? "▲" : "▼") \(size)%",
            spoken: "\(rounded > 0 ? "up" : "down") \(size)% from the previous day (calculated)")
    }
}
