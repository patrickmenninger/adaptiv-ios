import Foundation

/// A 12-hour time: "6:30" and "PM".
public struct Time12: Sendable, Equatable {
    public let time: String
    public let period: String

    public init(time: String, period: String) {
        self.time = time
        self.period = period
    }

    /// "6:30 PM", with a plain space.
    public var text: String { "\(time) \(period)" }
}

/// Port of `domain/time-format.ts`: every time shown to the user is 12-hour.
public enum TimeFormat {
    static func split12(hour: Int, minute: Int) -> Time12 {
        let h = hour % 12 == 0 ? 12 : hour % 12
        return Time12(time: "\(h):\(CivilTime.pad(minute, 2))", period: hour >= 12 ? "PM" : "AM")
    }

    /// From a wall-clock "HH:MM[:SS[.f]]"; nil for nil or an invalid time.
    public static func splitTime12(_ hhmm: String?) -> Time12? {
        guard let hhmm else { return nil }
        let parts = jsTrim(hhmm).split(separator: ":", omittingEmptySubsequences: false)
        func isDigits(_ text: Substring) -> Bool {
            !text.isEmpty && text.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
        }
        guard parts.count == 2 || parts.count == 3,
            isDigits(parts[0]), parts[0].utf8.count <= 2,
            isDigits(parts[1]), parts[1].utf8.count == 2,
            let hour = Int(parts[0]), let minute = Int(parts[1]),
            hour <= 23, minute <= 59
        else { return nil }
        if parts.count == 3 {
            let seconds = parts[2].split(separator: ".", omittingEmptySubsequences: false)
            guard seconds.count <= 2, seconds.allSatisfy(isDigits), seconds[0].utf8.count == 2
            else { return nil }
        }
        return split12(hour: hour, minute: minute)
    }

    public static func formatTime12(_ hhmm: String?) -> String? {
        splitTime12(hhmm)?.text
    }

    /// The wall clock of an instant in an IANA timezone; nil for a timezone this device does not know.
    public static func formatInstantTime12(_ date: Date, timeZone: String) -> String? {
        guard let zone = TimeZone(identifier: timeZone) else { return nil }
        let clock = DateText.wallClock(date, in: zone)
        return split12(hour: clock.hour, minute: clock.minute).text
    }

    /// Nil also for an unparseable instant.
    public static func formatInstantTime12(_ iso: String, timeZone: String) -> String? {
        Instant(iso).flatMap { formatInstantTime12($0.date, timeZone: timeZone) }
    }

    /// "3 Dec 2026, 6:30 PM"; nil for an unknown timezone.
    public static func mediumDateTime12(_ date: Date, timeZone: String) -> String? {
        guard let zone = TimeZone(identifier: timeZone),
            let time = formatInstantTime12(date, timeZone: timeZone)
        else { return nil }
        let day = CivilTime.date(epochDays: DateText.wallClock(date, in: zone).epochDays)
        return "\(day.day) \(DateText.britishMonths[day.month - 1]) \(DateText.displayYear(day.year)), \(time)"
    }
}
