import Foundation

// `sessionStats` of `domain/sessions/intervals.ts`: the totals of the strength header.

public struct SessionStats: Sendable, Equatable {
    /// Exercises whose every remaining set is logged.
    public let done: Int
    public let total: Int
    /// Logged sets.
    public let logged: Int
    /// Reps × weight over logged sets with a weight, each as Finish sends it. Nil when none has one.
    public let volumeKg: Double?

    public init(done: Int, total: Int, logged: Int, volumeKg: Double?) {
        self.done = done
        self.total = total
        self.logged = logged
        self.volumeKg = volumeKg
    }

    public init(_ blocks: [LogBlock], removed: Removals, unit: WeightUnit) {
        var done = 0
        var total = 0
        var logged = 0
        var volume = 0.0
        var weighted = 0
        for block in blocks where !removed.isRemoved(block) {
            total += 1
            let live = LoggerFocus.liveRows(block, removed: removed)
            let rows = live.filter(\.isLogged)
            if !rows.isEmpty, rows.count == live.count { done += 1 }
            logged += rows.count
            for row in rows {
                let reps = jsNumber(row.reps)
                let weight = typedNumber(row.weight) ?? .nan
                if reps.isFinite, weight.isFinite {
                    volume += reps * (row.exactKg ?? UnitFormat.toKg(weight, unit))
                    weighted += 1
                }
            }
        }
        self.init(done: done, total: total, logged: logged, volumeKg: weighted == 0 ? nil : volume)
    }
}
