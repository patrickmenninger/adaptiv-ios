import Foundation

/// The log a screen works on. Every edit is on disk when it returns, so a kill loses nothing. The store
/// is read again for each edit, so that changes made beside the screen are kept; when a save fails, the
/// copy here is the truth until one succeeds.
public struct SessionLogEditor: Sendable {
    public private(set) var log: SessionLog
    /// The last change is only in memory.
    public private(set) var saveFailed: Bool
    private let store: SessionLogStore

    public init(store: SessionLogStore, log: SessionLog, saveFailed: Bool = false) {
        self.store = store
        self.log = log
        self.saveFailed = saveFailed
    }

    @discardableResult
    public mutating func edit<Result>(now: Date, _ change: (inout SessionLog) -> Result) -> Result {
        var applied: (log: SessionLog, result: Result)?
        if !saveFailed {
            do {
                try store.update(log.sessionId, now: now) { stored in
                    let result = change(&stored)
                    applied = (stored, result)
                }
            } catch {
                saveFailed = true
            }
            if let applied, !saveFailed {
                log = applied.log
                return applied.result
            }
        }
        // The store has nothing to change or could not save it: the copy here is changed and written whole.
        let result: Result
        if let applied {
            log = applied.log
            result = applied.result
        } else {
            result = change(&log)
        }
        do {
            try store.write(log, now: now)
            saveFailed = false
        } catch {
            saveFailed = true
        }
        return result
    }

    /// Takes what was changed in the store beside this screen. Unsaved changes here stay.
    public mutating func reload() {
        guard !saveFailed, case .log(let stored) = try? store.read(log.sessionId) else { return }
        log = stored
    }
}
