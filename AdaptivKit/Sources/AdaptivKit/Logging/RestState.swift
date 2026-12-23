import Foundation

// The running rest, as the rest bar, the notification and the Live Activity all change and read it.
// `SessionLog.restTimer` is the one rest state.

/// What a button of the Live Activity asks for.
public enum RestAction: Sendable, Equatable {
    case add(seconds: Int)
    case skip
}

extension RestTimer {
    /// Names the timer a button was drawn for. Moving its end keeps the name, so that quick taps all count.
    public var key: String { rowKey?.wire ?? "" }

    public func isOver(now: Date) -> Bool { endsAtMs <= Rest.milliseconds(now) }
}

extension Rest {
    /// "01:30", as the web app writes a running clock.
    public static func clock(_ seconds: Int) -> String {
        let text = SessionClock.clock(seconds)
        return String(repeating: "0", count: max(0, 5 - text.count)) + text
    }

    /// Whole seconds left, never more than the timer's own length.
    public static func secondsLeft(_ timer: RestTimer, now: Date) -> Int {
        let left = timer.endsAt.timeIntervalSince(now).rounded(.up)
        return min(timer.total, max(0, Int(left)))
    }
}

extension SessionLog {
    /// Moves the running rest. Nothing happens without one, or when it is over: a late tap must never
    /// start a rest again.
    @discardableResult
    public mutating func adjustRest(by seconds: Int, now: Date) -> Bool {
        guard let timer = restTimer, !timer.isOver(now: now) else { return false }
        restTimer = timer.adjusted(by: seconds, now: now)
        return true
    }

    @discardableResult
    public mutating func skipRest() -> Bool {
        guard restTimer != nil else { return false }
        restTimer = nil
        return true
    }

    /// Drops a timer that has run out.
    @discardableResult
    public mutating func clearEndedRest(now: Date) -> Bool {
        guard let timer = restTimer, timer.isOver(now: now) else { return false }
        restTimer = nil
        return true
    }

    /// The server has this session as finished. The log may stay on this device, but nothing is running.
    public mutating func markOver() {
        isOver = true
        restTimer = nil
    }

    /// The rest a logged set of this block starts, and what its card shows; 0 is off.
    public func restSeconds(_ block: LogBlock) -> Int {
        Rest.seconds(block, overrides: rest, libraryDefault: exercise(block.exerciseId)?.defaultRestS)
    }

    /// "after round 2" in a superset, else the exercise with the number of a repeated one.
    public func restLabel(_ timer: RestTimer) -> String {
        guard let blockId = timer.blockId, let block = block(blockId) else { return timer.name ?? "Exercise" }
        if block.supersetId != nil, let rowKey = timer.rowKey,
            let index = block.rows.firstIndex(where: { $0.key == rowKey })
        {
            return "after round \(index + 1)"
        }
        return SessionBlocks.label(
            exercise(block.exerciseId)?.name ?? timer.name ?? "Exercise",
            occurrence: SessionBlocks.occurrenceNumbers(blocks)[block.id] ?? 1)
    }

    /// "Rest after round 01:30" for the header of an open superset; nil when its rest is off.
    public func restAfterRound(_ unit: LoggerFocus.Unit) -> String? {
        guard unit.supersetId != nil, let last = unit.blocks.last else { return nil }
        let seconds = restSeconds(last)
        return seconds > 0 ? "Rest after round \(Rest.clock(seconds))" : nil
    }
}

extension SessionLogStore {
    /// A button of the Live Activity, in one step. Nothing happens when the running rest is not the one
    /// the button was drawn for.
    /// - Returns: whether the log changed.
    @discardableResult
    public func applyRest(_ action: RestAction, sessionId: UUID, timerKey: String, now: Date) throws -> Bool {
        try update(sessionId, now: now) { log in
            guard !log.isOver, log.restTimer?.key == timerKey else { return false }
            switch action {
            case .add(let seconds): return log.adjustRest(by: seconds, now: now)
            case .skip: return log.skipRest()
            }
        } ?? false
    }
}
