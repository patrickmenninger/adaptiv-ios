import Foundation

// Ticking a set (`parseRow` and `toggleRow` of the web app's logger). The app and the "Log set" button
// of the Live Activity both go through here.

/// A row's values once they are known to be savable.
public struct SetValues: Sendable, Equatable {
    public let reps: Int
    /// In the display unit; nil: no added weight.
    public let weight: Double?
    public let rpe: Double?

    /// "100 kg × 5 · RPE 8"; without added weight "BW × 5", never 0.
    func text(unit: WeightUnit) -> String {
        let load = weight.map { "\(JSNumber.string($0)) \(unit.rawValue)" } ?? SessionText.bodyweight
        let base = "\(load) × \(reps)"
        return rpe.map { "\(base) · RPE \(JSNumber.string($0))" } ?? base
    }
}

public enum SetLogger {
    public struct Invalid: Error, Sendable, Equatable {
        /// The web app's sentence.
        public let message: String
    }

    public struct Logged: Sendable, Equatable {
        /// The rest timer this set started; nil: none (mid-round in a superset, or rest off).
        public let rest: RestTimer?
        /// "Bench Press · Set 3 of 4", or "" when nothing is left.
        public let nextLabel: String
        /// Its exercise or superset has no open set left.
        public let unitFinished: Bool
    }

    public enum Outcome: Sendable, Equatable {
        case logged(Logged)
        /// Nothing changed.
        case alreadyLogged
        /// The values cannot be saved; nothing changed.
        case refused(String)
        /// No such row, or it was removed; nothing changed.
        case notFound
    }

    public static func validate(_ row: LogRow, unit: WeightUnit) throws(Invalid) -> SetValues {
        guard let reps = typedNumber(row.reps), reps == reps.rounded(), reps >= 0, reps <= 1000 else {
            throw Invalid(message: "Reps must be a whole number from 0 to 1000.")
        }
        let weight = typedNumber(row.weight)
        if let message = WeightLimit.check(weight, unit: unit, exactKg: row.exactKg) {
            throw Invalid(message: message)
        }
        let rpe = typedNumber(row.rpe)
        if let rpe, !isValidRPE(rpe) { throw Invalid(message: "RPE must be 1 to 10 in steps of 0.5.") }
        return SetValues(reps: Int(reps), weight: weight, rpe: rpe)
    }

    static func isValidRPE(_ rpe: Double) -> Bool {
        rpe >= 1 && rpe <= 10 && (rpe * 2).truncatingRemainder(dividingBy: 1) == 0
    }

    /// Logs the row that is named, never another: validates it, records it, and starts the rest. It needs
    /// only the log, so it works without the server.
    public static func logSet(
        _ log: inout SessionLog, blockId: UUID, rowKey: UUID, setId: UUID = UUID(), now: Date
    ) -> Outcome {
        guard let block = log.block(blockId), let row = log.row(blockId, rowKey) else { return .notFound }
        if row.isLogged { return .alreadyLogged }
        if log.removals.isRemoved(block) || log.removals.isRemoved(row) { return .notFound }
        do {
            _ = try validate(row, unit: log.unit)
        } catch {
            return .refused(error.message)
        }
        log.logRow(blockId, rowKey, setId: setId, now: now)
        log.lastBlockId = blockId

        let exercises = Dictionary(log.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let removed = log.removals
        let next = NextSet.label(log.blocks, justLogged: blockId, removed: removed) {
            exercises[$0.exerciseId]?.name ?? "Exercise"
        }
        var started: RestTimer?
        // In a superset the rest starts only after the last member of the round.
        if Superset.restsAfter(log.blocks, blockId: blockId, rowKey: rowKey) {
            let exercise = exercises[block.exerciseId]
            let seconds = Rest.seconds(block, overrides: log.rest, libraryDefault: exercise?.defaultRestS)
            if seconds > 0 {
                started = RestTimer(
                    endsAtMs: Rest.milliseconds(now) + Double(seconds) * 1000, total: seconds, blockId: blockId,
                    rowKey: rowKey, name: exercise?.name ?? "Exercise", next: next)
            }
            log.restTimer = started
        }
        let unit = LoggerFocus.units(log.blocks).first { $0.blocks.contains { $0.id == blockId } }
        let finished = unit.map { LoggerFocus.isDone($0, removed: removed) } ?? false
        return .logged(Logged(rest: started, nextLabel: next, unitFinished: finished))
    }

    /// Unticks a row and stops the timer it started.
    public static func unlogSet(_ log: inout SessionLog, blockId: UUID, rowKey: UUID) {
        guard log.row(blockId, rowKey)?.isLogged == true else { return }
        log.unlogRow(blockId, rowKey)
    }
}

extension SessionLogStore {
    /// "Log set" of the Live Activity, in one step: ticks the row the button names, and only while it is
    /// still the set to do next. A button on an old picture does nothing.
    /// - Returns: whether the set was logged.
    @discardableResult
    public func logShownSet(sessionId: UUID, blockId: UUID, rowKey: UUID, setId: UUID = UUID(), now: Date) throws
        -> Bool
    {
        try update(sessionId, now: now) { log in
            guard !log.isOver, let upcoming = log.upcomingSet(after: log.restTimer),
                upcoming.next.block.id == blockId, upcoming.next.row.key == rowKey
            else { return false }
            let outcome = SetLogger.logSet(&log, blockId: blockId, rowKey: rowKey, setId: setId, now: now)
            if case .logged = outcome { return true }
            return false
        } ?? false
    }
}
