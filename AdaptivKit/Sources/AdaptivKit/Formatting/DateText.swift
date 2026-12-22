import Foundation

public enum CalendarDateStyle: Sendable, CaseIterable {
    /// "28 Oct 2026"
    case medium
    /// "Wed 28 Oct"
    case weekday
    /// "Wed, 28 Oct 2026"
    case weekdayYear
}

/// Port of `lib/dates.ts`. The names are built in, so the device locale has no effect.
public enum DateText {
    static let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static let usMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    /// en-GB, as the web app's ICU prints it: September is "Sept".
    static let britishMonths = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]

    static func wallClock(_ date: Date, in zone: TimeZone) -> (epochDays: Int, hour: Int, minute: Int, second: Int) {
        CivilTime.wallClock(
            secondsSinceEpoch: date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date)))
    }

    /// JavaScript writes the year before 1 AD as an era year: 0000 is "1".
    static func displayYear(_ year: Int) -> String {
        String(year <= 0 ? 1 - year : year)
    }

    /// The calendar date of `now` in an IANA timezone; nil for a timezone this device does not know.
    public static func today(in timeZone: String, now: Date = Date()) -> CalendarDate? {
        guard let zone = TimeZone(identifier: timeZone) else { return nil }
        let day = CivilTime.date(epochDays: wallClock(now, in: zone).epochDays)
        return CalendarDate(year: day.year, month: day.month, day: day.day)
    }

    public static func tomorrow(in timeZone: String, now: Date = Date()) -> CalendarDate? {
        guard let today = today(in: timeZone, now: now) else { return nil }
        let day = CivilTime.date(epochDays: today.epochDays + 1)
        return CalendarDate(year: day.year, month: day.month, day: day.day)
    }

    /// The local calendar date of an ISO timestamp.
    public static func localDate(of iso: String, timeZone: String) -> CalendarDate? {
        Instant(iso).flatMap { today(in: timeZone, now: $0.date) }
    }

    /// A calendar date in words (en-GB). Anything that is not a real date is returned unchanged.
    public static func formatCalendarDate(_ date: String, style: CalendarDateStyle = .medium) -> String {
        guard let value = CalendarDate(date) else { return date }
        let weekday = weekdays[value.weekday]
        let month = britishMonths[value.month - 1]
        let year = displayYear(value.year)
        return switch style {
        case .medium: "\(value.day) \(month) \(year)"
        case .weekday: "\(weekday) \(value.day) \(month)"
        case .weekdayYear: "\(weekday), \(value.day) \(month) \(year)"
        }
    }

    /// "Wed, Oct 28, 2026" (year optional). Like JavaScript `Date`, a day past the month's end up
    /// to 31 rolls into the next month; other bad text is returned unchanged.
    public static func formatShortDate(_ date: String, withYear: Bool = true) -> String {
        var scanner = ASCIIScanner(date)
        guard let year = scanner.number(digits: 4), scanner.expect("-"),
            let month = scanner.number(digits: 2), scanner.expect("-"),
            let dayOfMonth = scanner.number(digits: 2), scanner.isAtEnd,
            (1...12).contains(month), (1...31).contains(dayOfMonth)
        else { return date }
        let epochDays = CivilTime.days(year: year, month: month, day: 1) + dayOfMonth - 1
        let value = CivilTime.date(epochDays: epochDays)
        let text = "\(weekdays[CivilTime.weekday(epochDays: epochDays)]), \(usMonths[value.month - 1]) \(value.day)"
        return withYear ? "\(text), \(displayYear(value.year))" : text
    }

    /// "Sat, Oct 25 · 1:43 AM", with the year when it differs from that of `now`.
    /// An unparseable timestamp is returned unchanged; nil for an unknown timezone.
    public static func formatDateTime(_ iso: String, timeZone: String, now: Date = Date()) -> String? {
        guard let at = Instant(iso)?.date else { return iso }
        return formatDateTime(at, timeZone: timeZone, now: now)
    }

    /// The same, for a decoded instant.
    public static func formatDateTime(_ at: Date, timeZone: String, now: Date = Date()) -> String? {
        guard let zone = TimeZone(identifier: timeZone),
            let time = TimeFormat.formatInstantTime12(at, timeZone: timeZone)
        else { return nil }
        let epochDays = wallClock(at, in: zone).epochDays
        let day = CivilTime.date(epochDays: epochDays)
        var text = "\(weekdays[CivilTime.weekday(epochDays: epochDays)]), \(usMonths[day.month - 1]) \(day.day)"
        if day.year != CivilTime.date(epochDays: wallClock(now, in: zone).epochDays).year {
            text += ", \(displayYear(day.year))"
        }
        return "\(text) · \(time)"
    }
}
