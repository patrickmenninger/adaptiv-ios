import Foundation

/// The month grid where any number of days can be ticked (`domain/plan/assign-days.ts`): planning one
/// workout on several days, and later assigning a general workout.
public enum DaySelection {
    public static let limit = 60

    /// Adds or removes `date`. Adding beyond the limit changes nothing and says why.
    public static func toggle(
        _ date: CalendarDate, in selected: [CalendarDate], limit: Int = limit
    ) -> (selected: [CalendarDate], error: String?) {
        if selected.contains(date) { return (selected.filter { $0 != date }, nil) }
        if selected.count >= limit { return (selected, "Choose at most \(limit) days at a time.") }
        return ((selected + [date]).sorted(), nil)
    }

    /// The first day of the month holding `date`.
    public static func monthStart(_ date: CalendarDate) -> CalendarDate {
        CalendarDate(year: date.year, month: date.month, day: 1) ?? date
    }

    /// The first day of a month before or after; the same month where the calendar ends.
    public static func shiftMonth(_ date: CalendarDate, _ months: Int) -> CalendarDate {
        (try? CalendarMath.shiftMonth(monthStart(date), months)) ?? monthStart(date)
    }

    /// The month in weeks from `weekStart`; days of the neighbouring months are nil.
    public static func cells(_ month: CalendarDate, weekStart: WeekStart) -> [CalendarDate?] {
        let grid = (try? CalendarMath.monthGrid(monthStart(month), weekStart: weekStart)) ?? []
        return grid.flatMap { $0 }.map { $0.month == month.month ? $0 : nil }
    }

    /// "Thursday 5 November 2026".
    public static func fullDate(_ date: CalendarDate) -> String {
        "\(CalendarText.longWeekdays[date.weekday]) \(date.day) \(CalendarText.monthTitle(date))"
    }

    /// The spoken name of a day button.
    public static func dayLabel(_ date: CalendarDate, today: Bool, planned: Bool = false) -> String {
        fullDate(date) + (today ? ", today" : "") + (planned ? ", already planned" : "")
    }

    public static func countLabel(_ count: Int) -> String {
        "\(count) \(count == 1 ? "day" : "days") selected"
    }
}
