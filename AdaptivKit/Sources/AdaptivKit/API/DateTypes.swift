import Foundation

/// A day in the user's timezone, `YYYY-MM-DD`. It is not a moment and is never converted
/// between timezones. Arithmetic is proleptic Gregorian, like the web app.
public struct CalendarDate: Sendable, Hashable, Comparable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Nil unless the values name a real date with a year from 0 to 9999.
    public init?(year: Int, month: Int, day: Int) {
        guard (0...9999).contains(year), (1...12).contains(month),
            day >= 1, day <= CivilTime.daysInMonth(year: year, month: month)
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// 1 January 1970, for a value that must exist before the real one is known.
    public static let epoch = CalendarDate(known: 1970, 1, 1)

    private init(known year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Nil unless `text` is exactly `YYYY-MM-DD` and a real date.
    public init?(_ text: String) {
        var scanner = ASCIIScanner(text)
        guard let year = scanner.number(digits: 4), scanner.expect("-"),
            let month = scanner.number(digits: 2), scanner.expect("-"),
            let day = scanner.number(digits: 2), scanner.isAtEnd
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var description: String {
        "\(CivilTime.pad(year, 4))-\(CivilTime.pad(month, 2))-\(CivilTime.pad(day, 2))"
    }

    public static func < (lhs: CalendarDate, rhs: CalendarDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = CalendarDate(text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not a YYYY-MM-DD date"))
        }
        self = value
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    /// Days since 1970-01-01.
    var epochDays: Int { CivilTime.days(year: year, month: month, day: day) }

    /// Sunday = 0 ... Saturday = 6.
    var weekday: Int { CivilTime.weekday(epochDays: epochDays) }
}

/// A moment: ISO 8601 with `Z` or an offset and up to six fractional digits.
public struct Instant: Sendable, Hashable, Comparable, Codable {
    public let date: Date

    public init(_ date: Date) {
        self.date = date
    }

    public init?(_ text: String) {
        var scanner = ASCIIScanner(text)
        guard let year = scanner.number(digits: 4), scanner.expect("-"),
            let month = scanner.number(digits: 2), scanner.expect("-"),
            let day = scanner.number(digits: 2), scanner.expect("T"),
            let hour = scanner.number(digits: 2), scanner.expect(":"),
            let minute = scanner.number(digits: 2), scanner.expect(":"),
            let second = scanner.number(digits: 2),
            let calendarDate = CalendarDate(year: year, month: month, day: day),
            hour <= 23, minute <= 59, second <= 59
        else { return nil }

        var fraction = 0.0
        if scanner.expect(".") {
            let digits = scanner.digitRun()
            guard (1...6).contains(digits.count), let value = Int(digits) else { return nil }
            var divisor = 1.0
            for _ in 0..<digits.count { divisor *= 10 }
            fraction = Double(value) / divisor
        }

        var offset = 0
        if !scanner.expect("Z") {
            let sign: Int
            if scanner.expect("+") {
                sign = 1
            } else if scanner.expect("-") {
                sign = -1
            } else {
                return nil
            }
            guard let offsetHours = scanner.number(digits: 2), scanner.expect(":"),
                let offsetMinutes = scanner.number(digits: 2),
                offsetHours <= 23, offsetMinutes <= 59
            else { return nil }
            offset = sign * (offsetHours * 3600 + offsetMinutes * 60)
        }
        guard scanner.isAtEnd else { return nil }

        let whole = calendarDate.epochDays * 86_400 + hour * 3600 + minute * 60 + second - offset
        date = Date(timeIntervalSince1970: Double(whole) + fraction)
    }

    public static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.date < rhs.date }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = Instant(text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not an ISO 8601 instant"))
        }
        self = value
    }

    /// Encodes in UTC with microseconds.
    public func encode(to encoder: any Encoder) throws {
        let microseconds = Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
        var seconds = microseconds / 1_000_000
        var fraction = microseconds % 1_000_000
        if fraction < 0 {
            fraction += 1_000_000
            seconds -= 1
        }
        let clock = CivilTime.wallClock(secondsSinceEpoch: Double(seconds))
        let day = CivilTime.date(epochDays: clock.epochDays)
        let text =
            "\(CivilTime.pad(day.year, 4))-\(CivilTime.pad(day.month, 2))-\(CivilTime.pad(day.day, 2))"
            + "T\(CivilTime.pad(clock.hour, 2)):\(CivilTime.pad(clock.minute, 2)):\(CivilTime.pad(clock.second, 2))"
            + ".\(CivilTime.pad(Int(fraction), 6))Z"
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
