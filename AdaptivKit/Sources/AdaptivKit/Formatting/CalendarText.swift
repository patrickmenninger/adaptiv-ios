import Foundation

/// The Calendar's dates and totals in words, as the web app prints them. The names are built in, so
/// the device locale has no effect.
public enum CalendarText {
    static let longWeekdays = [
        "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
    ]
    static let longMonths = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
        "November", "December",
    ]

    /// "1 h 09" or "15 min".
    public static func totalTime(_ seconds: Double) -> String {
        let minutes = Int(JSNumber.round(seconds / 60))
        let hours = minutes / 60
        return hours > 0 ? "\(hours) h \(CivilTime.pad(minutes % 60, 2))" : "\(minutes) min"
    }

    /// "2 h 22 done · 7 h 40 planned"; "" when neither is known.
    public static func weekTotals(_ totals: WeekTotals) -> String {
        [
            totals.doneS.map { "\(totalTime($0)) done" },
            totals.plannedS.map { "\(totalTime($0)) planned" },
        ].compactMap { $0 }.joined(separator: " · ")
    }

    /// "7 – 13 December", or "30 Nov – 6 Dec" when the week spans two months.
    public static func weekRange(_ start: CalendarDate, _ end: CalendarDate) -> String {
        if start.year == end.year && start.month == end.month {
            return "\(start.day) – \(end.day) \(longMonths[end.month - 1])"
        }
        return "\(start.day) \(DateText.britishMonths[start.month - 1]) – \(end.day) "
            + DateText.britishMonths[end.month - 1]
    }

    /// "Thursday 3 Dec".
    public static func dayTitle(_ date: CalendarDate) -> String {
        "\(longWeekdays[date.weekday]) \(date.day) \(DateText.britishMonths[date.month - 1])"
    }

    /// "December 2026".
    public static func monthTitle(_ date: CalendarDate) -> String {
        "\(longMonths[date.month - 1]) \(DateText.displayYear(date.year))"
    }

    /// "Thursday, December 3, 2026".
    public static func longDate(_ date: CalendarDate) -> String {
        "\(monthDay(date)), \(DateText.displayYear(date.year))"
    }

    /// "Thursday, December 3".
    public static func monthDay(_ date: CalendarDate) -> String {
        "\(longWeekdays[date.weekday]), \(longMonths[date.month - 1]) \(date.day)"
    }

    /// "THU".
    public static func shortWeekday(_ date: CalendarDate) -> String {
        DateText.weekdays[date.weekday].uppercased()
    }

    public static func weekday(_ date: CalendarDate) -> String { longWeekdays[date.weekday] }

    /// "Wednesday 23".
    public static func popupTitle(_ date: CalendarDate) -> String {
        "\(longWeekdays[date.weekday]) \(date.day)"
    }
}
