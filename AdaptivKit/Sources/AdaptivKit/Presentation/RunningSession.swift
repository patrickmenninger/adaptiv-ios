import Foundation

/// How the running session reads, on the bar above the tabs and on its own screen.
extension ActiveSessionViewData.Session {
    public var displayTitle: String {
        title ?? "Unplanned \(kind.rawValue) workout"
    }

    /// "strength" or the cardio sport.
    public var workoutType: String {
        sport?.rawValue ?? kind.rawValue
    }

    /// "Paused", or the active time so far.
    public func dockTime(now: Date) -> String {
        let clock = events.map { SessionClockEvent(event: $0.event.rawValue, at: $0.at.date) }
        return SessionClock.dockTime(status: status.rawValue, events: clock, now: now)
    }

    /// The web app's confirmation text for Discard.
    public static let discardConfirmation = "Delete this workout and all logged sets? This can't be undone."
}
