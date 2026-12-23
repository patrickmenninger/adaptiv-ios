import Foundation

/// The calendar of the date pickers. Calendar dates have no timezone, so it is UTC, and only the first
/// day of its week follows the profile, so that no day changes.
public enum PickerCalendar {
    /// - Parameters:
    ///   - weekStart: The profile's; nil while none is known.
    ///   - deviceFirstWeekday: Used then. 1 = Sunday ... 7 = Saturday.
    public static func make(weekStart: WeekStart?, deviceFirstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.firstWeekday = weekStart.map { $0.rawValue + 1 } ?? deviceFirstWeekday
        return calendar
    }
}
