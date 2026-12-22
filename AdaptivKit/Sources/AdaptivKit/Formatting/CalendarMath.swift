import Foundation

/// The day a week starts: 0 = Sunday ... 6 = Saturday.
public enum WeekStart: Int, Sendable, Codable, CaseIterable {
    case sunday, monday, tuesday, wednesday, thursday, friday, saturday

    public static let `default` = WeekStart.monday

    /// A stored or parsed value; anything else is Monday.
    public init(lenient value: Double?) {
        if let value, value.rounded() == value, value >= 0, value <= 6,
            let start = WeekStart(rawValue: Int(value))
        {
            self = start
        } else {
            self = .default
        }
    }

    /// "wednesday": the week start as the coach reads it.
    public var name: String {
        ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"][rawValue]
    }
}

public enum CalendarViewMode: String, Sendable {
    case week, month
}

public enum WeekdayHeaderStyle: Sendable {
    case short, narrow
}

public struct CalendarDateOutOfRange: Error, Equatable {}

/// Port of `domain/calendar/dates.ts`.
public enum CalendarMath {
    /// The Calendar's range: every week and month grid around it stays inside years 1-9999.
    public static let minDate = "0001-02-01"
    public static let maxDate = "9999-11-30"

    public static func isCalendarDate(_ text: String) -> Bool {
        guard let date = CalendarDate(text) else { return false }
        return isInRange(date)
    }

    private static func isInRange(_ date: CalendarDate) -> Bool {
        date.description >= minDate && date.description <= maxDate
    }

    private static func make(year: Int, month: Int, day: Int) throws -> CalendarDate {
        guard (1...9999).contains(year), let date = CalendarDate(year: year, month: month, day: day)
        else { throw CalendarDateOutOfRange() }
        return date
    }

    /// Throws outside years 1-9999.
    public static func addDays(_ date: CalendarDate, _ days: Int) throws -> CalendarDate {
        let result = CivilTime.date(epochDays: date.epochDays + days)
        return try make(year: result.year, month: result.month, day: result.day)
    }

    public static func weekRange(
        _ date: CalendarDate, weekStart: WeekStart
    ) throws -> (start: CalendarDate, end: CalendarDate) {
        let daysIn = (date.weekday - weekStart.rawValue + 7) % 7
        let start = try addDays(date, -daysIn)
        return (start, try addDays(start, 6))
    }

    /// The seven headers in week order: "Mon"... or "M"....
    public static func weekdayHeaders(weekStart: WeekStart, style: WeekdayHeaderStyle) -> [String] {
        let names =
            style == .short ? DateText.weekdays : ["S", "M", "T", "W", "T", "F", "S"]
        return (0..<7).map { names[(weekStart.rawValue + $0) % 7] }
    }

    /// Moves by whole months, clamping the day to the target month's length.
    public static func shiftMonth(_ date: CalendarDate, _ months: Int) throws -> CalendarDate {
        let total = date.year * 12 + date.month - 1 + months
        guard total >= 0 else { throw CalendarDateOutOfRange() }
        let year = total / 12
        let month = total % 12 + 1
        return try make(
            year: year, month: month,
            day: min(date.day, CivilTime.daysInMonth(year: year, month: month)))
    }

    /// Weeks of 7 dates covering the month, padded with adjacent-month days.
    public static func monthGrid(_ date: CalendarDate, weekStart: WeekStart) throws -> [[CalendarDate]] {
        let first = try make(year: date.year, month: date.month, day: 1)
        let last = try make(
            year: date.year, month: date.month,
            day: CivilTime.daysInMonth(year: date.year, month: date.month))
        var weeks: [[CalendarDate]] = []
        var start = try weekRange(first, weekStart: weekStart).start
        while start <= last {
            weeks.append(try (0..<7).map { try addDays(start, $0) })
            if try addDays(start, 6) >= last { break }
            start = try addDays(start, 7)
        }
        return weeks
    }

    /// The previous and next week or month, or nil where that leaves the Calendar's range.
    public static func neighbours(
        _ view: CalendarViewMode, _ date: CalendarDate
    ) -> (prev: CalendarDate?, next: CalendarDate?) {
        func step(_ n: Int) -> CalendarDate? {
            let moved =
                view == .month ? try? shiftMonth(date, n) : try? addDays(date, 7 * n)
            return moved.flatMap { isInRange($0) ? $0 : nil }
        }
        return (step(-1), step(1))
    }
}
