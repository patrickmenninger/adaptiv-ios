import Foundation

/// The presses of the Live Activity's buttons that did something, to stop a double tap from logging two
/// sets: the next set's button appears under the finger at once when no rest starts, and "Log set" may
/// appear where Skip was.
public struct ActivityPresses: Sendable {
    public static let logGuardSeconds: TimeInterval = 1.5

    private var last: [UUID: Date] = [:]

    public init() {}

    /// Only "Log set" waits. +30 s and Skip are never held back.
    public func allowsLog(_ sessionId: UUID, now: Date) -> Bool {
        guard let last = last[sessionId] else { return true }
        // Either way round, so that a clock set back does not block the button.
        return abs(now.timeIntervalSince(last)) >= Self.logGuardSeconds
    }

    /// A press that changed the log.
    public mutating func accepted(_ sessionId: UUID, now: Date) {
        last[sessionId] = now
    }
}
