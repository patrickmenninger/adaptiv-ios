import Foundation

/// An event of a session, as the live clock needs it.
public struct SessionClockEvent: Sendable, Equatable {
    public let event: String
    public let at: Date

    public init(event: String, at: Date) {
        self.event = event
        self.at = at
    }
}

/// Port of `domain/sessions/duration.ts`.
public enum SessionClock {
    /// Same-instant events order start, resume, pause, finish.
    private static let rank = ["start": 0, "resume": 1, "pause": 2, "finish": 3]

    /// Active seconds: the sum of start/resume to pause/finish. An open interval counts up to `now`
    /// when given. Other events are ignored. At most 48 h.
    public static func activeSeconds(_ events: [SessionClockEvent], now: Date? = nil) -> Int {
        var open: Date?
        var total = 0.0
        for event in ordered(events) {
            if event.event == "start" || event.event == "resume" {
                if open == nil { open = event.at }
            } else if let started = open {
                total += event.at.timeIntervalSince(started)
                open = nil
            }
        }
        if let open, let now { total += max(0, now.timeIntervalSince(open)) }
        return min(Int(JSNumber.round(total)), 172_800)
    }

    /// When the interval that is still running began; nil while paused or finished.
    public static func openSince(_ events: [SessionClockEvent]) -> Date? {
        var open: Date?
        for event in ordered(events) {
            if event.event == "start" || event.event == "resume" {
                if open == nil { open = event.at }
            } else {
                open = nil
            }
        }
        return open
    }

    private static func ordered(_ events: [SessionClockEvent]) -> [SessionClockEvent] {
        events.filter { rank[$0.event] != nil }.sorted {
            $0.at != $1.at ? $0.at < $1.at : (rank[$0.event] ?? 0) < (rank[$1.event] ?? 0)
        }
    }

    /// "m:ss", or "h:mm:ss" from one hour up.
    public static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let tail = CivilTime.pad(s % 60, 2)
        if s >= 3600 { return "\(s / 3600):\(CivilTime.pad((s % 3600) / 60, 2)):\(tail)" }
        return "\((s % 3600) / 60):\(tail)"
    }

    /// "Paused" while paused, else the live active time.
    public static func dockTime(status: String, events: [SessionClockEvent], now: Date) -> String {
        status == "paused" ? "Paused" : clock(activeSeconds(events, now: now))
    }
}
