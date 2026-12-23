import Foundation

// Port of `domain/sessions/time-edit.ts` and of the form of `edit-time.tsx`.

public enum TimeEdit {
    public static let reasonLimit = 500
    public static let maxDurationS = 172_800

    /// "YYYY-MM-DDTHH:MM" of a moment on the wall clock of `timeZone`; nil for a zone this device does
    /// not know.
    public static func dateTimeLocal(_ date: Date, timeZone: String) -> String? {
        guard let zone = TimeZone(identifier: timeZone) else { return nil }
        let clock = DateText.wallClock(date, in: zone)
        let day = CivilTime.date(epochDays: clock.epochDays)
        return "\(CivilTime.pad(day.year, 4))-\(CivilTime.pad(day.month, 2))-\(CivilTime.pad(day.day, 2))"
            + "T\(CivilTime.pad(clock.hour, 2)):\(CivilTime.pad(clock.minute, 2))"
    }

    /// "h:mm" or plain minutes to seconds; nil for anything else.
    public static func parseDuration(_ input: String) -> Int? {
        let text = jsTrim(input)
        func number(_ part: Substring, _ count: ClosedRange<Int>) -> Int? {
            guard count.contains(part.count), part.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(part)
        }
        let parts = text.split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1:
            return number(parts[0], 1...5).map { $0 * 60 }
        case 2:
            guard let hours = number(parts[0], 1...3), let minutes = number(parts[1], 2...2), minutes < 60
            else { return nil }
            return hours * 3600 + minutes * 60
        default:
            return nil
        }
    }

    /// Seconds as "h:mm", rounded down to the minute.
    public static func formatDuration(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        return "\(minutes / 60):\(CivilTime.pad(minutes % 60, 2))"
    }
}

/// The fields of "Edit time". A field left as it was is sent as `null`, so that the server keeps the
/// stored value with its seconds.
public struct EditTimeForm: Sendable, Equatable {
    public struct Problem: Error, Sendable, Equatable {
        public let message: String
    }

    public var start: Date
    /// "h:mm".
    public var duration: String
    public var reason = ""
    /// The profile's timezone, in which the start is shown and sent.
    public let timeZone: String
    private let loadedStart: String
    private let loadedDuration: String

    /// Nil for a timezone this device does not know, in which no wall clock can be read.
    public init?(startedAt: Date, activeDurationS: Int?, timeZone: String) {
        guard let loaded = TimeEdit.dateTimeLocal(startedAt, timeZone: timeZone) else { return nil }
        start = startedAt
        self.timeZone = timeZone
        loadedStart = loaded
        loadedDuration = activeDurationS.map(TimeEdit.formatDuration) ?? ""
        duration = loadedDuration
    }

    public func body() throws(Problem) -> TimesBody {
        var seconds: Int?
        if duration != loadedDuration {
            guard let parsed = TimeEdit.parseDuration(duration) else {
                throw Problem(message: "Enter the duration as h:mm, for example 1:15.")
            }
            guard parsed >= 1 else { throw Problem(message: "Duration must be at least 1 minute.") }
            guard parsed <= TimeEdit.maxDurationS else {
                throw Problem(message: "Duration must be at most 48 hours.")
            }
            seconds = parsed
        }
        let local = TimeEdit.dateTimeLocal(start, timeZone: timeZone)
        let why = jsTrim(reason)
        guard why.utf16.count <= TimeEdit.reasonLimit else {
            throw Problem(message: "Reason must be at most \(TimeEdit.reasonLimit) characters.")
        }
        return TimesBody(
            startedLocal: local == loadedStart ? nil : local, activeDurationS: seconds,
            reason: why.isEmpty ? nil : why)
    }
}
