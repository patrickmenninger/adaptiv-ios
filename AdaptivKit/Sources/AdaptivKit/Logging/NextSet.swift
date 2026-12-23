import Foundation

// Ports of `domain/sessions/next-set.ts` and `next-set-label.ts`.

/// The planned sets and exercises the log has removed.
public struct Removals: Sendable, Equatable {
    public var sets: Set<UUID>
    public var exercises: Set<UUID>

    public init(sets: Set<UUID> = [], exercises: Set<UUID> = []) {
        self.sets = sets
        self.exercises = exercises
    }

    public init(_ deviations: [LogDeviation]) {
        self.init(
            sets: Set(deviations.compactMap { $0.kind == .removedSet ? $0.plannedSetId : nil }),
            exercises: Set(deviations.compactMap { $0.kind == .removedExercise ? $0.plannedExerciseId : nil }))
    }

    public func isRemoved(_ block: LogBlock) -> Bool {
        block.plannedExerciseId.map(exercises.contains) ?? false
    }

    public func isRemoved(_ row: LogRow) -> Bool {
        row.plannedSetId.map(sets.contains) ?? false
    }
}

public struct NextSet: Sendable, Equatable {
    public let block: LogBlock
    public let row: LogRow

    /// The rows still to do: not logged and not removed.
    public static func openRows(_ block: LogBlock, removed: Removals) -> [LogRow] {
        if removed.isRemoved(block) { return [] }
        return block.rows.filter { !$0.isLogged && !removed.isRemoved($0) }
    }

    /// The next set to do, or nil when nothing is left. `prefer`, the block last logged in, stays
    /// current while it has open rows.
    public static func open(_ blocks: [LogBlock], removed: Removals, prefer: UUID? = nil) -> NextSet? {
        if let preferred = blocks.first(where: { $0.id == prefer }),
            let row = openRows(preferred, removed: removed).first
        {
            return NextSet(block: preferred, row: row)
        }
        for block in blocks {
            if let row = openRows(block, removed: removed).first { return NextSet(block: block, row: row) }
        }
        return nil
    }

    /// "Bench Press · Set 3 of 4": the set to do next; "" when nothing is left. The number is the row's
    /// place in its card and the total counts removed sets too.
    public static func label(
        _ blocks: [LogBlock], justLogged: UUID?, removed: Removals, nameOf: (LogBlock) -> String
    ) -> String {
        guard let next = Superset.nextInRound(blocks, justLogged: justLogged, removed: removed),
            let index = next.block.rows.firstIndex(where: { $0.key == next.row.key })
        else { return "" }
        let name = SessionBlocks.label(
            nameOf(next.block), occurrence: SessionBlocks.occurrenceNumbers(blocks)[next.block.id] ?? 1)
        return "\(name) · Set \(index + 1) of \(next.block.rows.count)"
    }
}
