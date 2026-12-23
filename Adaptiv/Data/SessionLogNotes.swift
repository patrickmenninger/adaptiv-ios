import AdaptivKit
import Foundation
import os

extension SessionLogStore {
    private var logger: Logger { Logger(subsystem: "Adaptiv", category: "session-log") }

    /// Records that this device started the session. A failure only means that the logger warns that
    /// sets may exist elsewhere, so the start itself does not fail.
    func noteStarted(_ sessionId: UUID) {
        do {
            try markStartedHere(sessionId)
        } catch {
            logger.error("Noting a start failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    /// Marks a log that stays on this device as not running any more, which stops its rest, its
    /// notification and its Live Activity.
    func noteOver(_ sessionId: UUID) {
        do {
            try update(sessionId, now: Date()) { $0.markOver() }
        } catch {
            logger.error("Noting an end failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    /// Removes the log after the server confirmed the end of the session. Later writes are ignored even
    /// when the file cannot be removed.
    func finished(_ sessionId: UUID) {
        do {
            try end(sessionId)
        } catch {
            logger.error("Removing a log failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}
