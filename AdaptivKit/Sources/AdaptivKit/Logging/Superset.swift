import Foundation

// Port of `domain/sessions/superset.ts`: groups of two or more neighbouring blocks. Labels are
// `SessionText.supersetLabels`.

public enum Superset {
    static func renumbered(_ blocks: [LogBlock]) -> [LogBlock] {
        blocks.enumerated().map { index, block in
            var block = block
            block.position = index
            return block
        }
    }

    /// Clears the mark of every group with fewer than two members.
    private static func dissolveLone(_ blocks: [LogBlock]) -> [LogBlock] {
        var count: [UUID: Int] = [:]
        for block in blocks { if let id = block.supersetId { count[id, default: 0] += 1 } }
        return blocks.map { block in
            var block = block
            if let id = block.supersetId, (count[id] ?? 0) < 2 { block.supersetId = nil }
            return block
        }
    }

    /// Groups the blocks `ids`: they move next to the first of them and keep their order. Fewer than two
    /// existing ids changes nothing.
    public static func group(_ blocks: [LogBlock], _ ids: [UUID], as supersetId: UUID) -> [LogBlock] {
        let wanted = Set(ids)
        let selected = blocks.filter { wanted.contains($0.id) }
        guard selected.count >= 2 else { return blocks }
        var result: [LogBlock] = []
        var placed = false
        for block in blocks {
            if !wanted.contains(block.id) {
                result.append(block)
            } else if !placed {
                placed = true
                for var member in selected {
                    member.supersetId = supersetId
                    result.append(member)
                }
            }
        }
        return renumbered(dissolveLone(result))
    }

    /// Takes one block out of its group; a group left with one block dissolves.
    public static func ungroup(_ blocks: [LogBlock], _ blockId: UUID) -> [LogBlock] {
        guard blocks.contains(where: { $0.id == blockId && $0.supersetId != nil }) else { return blocks }
        return dissolveLone(
            blocks.map { block in
                var block = block
                if block.id == blockId { block.supersetId = nil }
                return block
            })
    }

    static func members(_ blocks: [LogBlock], of blockId: UUID) -> [LogBlock] {
        guard let id = blocks.first(where: { $0.id == blockId })?.supersetId else { return [] }
        return blocks.filter { $0.supersetId == id }
    }

    /// The next set after logging in `justLogged`. In a superset: set n of the next member that still
    /// has one open, after the last member set n+1 of the first. Else `NextSet.open`.
    public static func nextInRound(_ blocks: [LogBlock], justLogged: UUID?, removed: Removals) -> NextSet? {
        let group = justLogged.map { members(blocks, of: $0) } ?? []
        if let at = group.firstIndex(where: { $0.id == justLogged }) {
            let n = group[at].rows.filter(\.isLogged).count
            let order =
                group[(at + 1)...].map { (block: $0, round: n) } + group[...at].map { (block: $0, round: n + 1) }
            for (block, round) in order {
                if let row = NextSet.openRows(block, removed: removed).first,
                    block.rows.filter(\.isLogged).count < round
                {
                    return NextSet(block: block, row: row)
                }
            }
        }
        return NextSet.open(blocks, removed: removed, prefer: justLogged)
    }

    /// Whether finishing a set of this block starts the rest timer: always outside a superset, else only
    /// for the last member with a set left in the round.
    public static func restsAfter(_ blocks: [LogBlock], blockId: UUID, rowKey: UUID? = nil) -> Bool {
        let group = members(blocks, of: blockId)
        guard !group.isEmpty, let at = group.firstIndex(where: { $0.id == blockId }) else { return true }
        guard let rowKey, let n = group[at].rows.firstIndex(where: { $0.key == rowKey }) else {
            return at == group.count - 1
        }
        return !group[(at + 1)...].contains { $0.rows.indices.contains(n) && !$0.rows[n].isLogged }
    }

    /// The ranges that move together: a superset is one unit, any other block its own.
    private static func units(_ blocks: [LogBlock]) -> [ClosedRange<Int>] {
        var result: [ClosedRange<Int>] = []
        var i = 0
        while i < blocks.count {
            var j = i
            if let id = blocks[i].supersetId {
                while j + 1 < blocks.count, blocks[j + 1].supersetId == id { j += 1 }
            }
            result.append(i...j)
            i = j + 1
        }
        return result
    }

    private static func neighbours(
        _ blocks: [LogBlock], _ blockId: UUID, _ direction: Int
    ) -> (mine: ClosedRange<Int>, other: ClosedRange<Int>)? {
        guard let index = blocks.firstIndex(where: { $0.id == blockId }) else { return nil }
        let all = units(blocks)
        guard let k = all.firstIndex(where: { $0.contains(index) }), all.indices.contains(k + direction) else {
            return nil
        }
        return (all[k], all[k + direction])
    }

    /// Whether the unit holding the block can move one unit up (-1) or down (1).
    public static func canMoveUnit(_ blocks: [LogBlock], _ blockId: UUID, _ direction: Int) -> Bool {
        neighbours(blocks, blockId, direction) != nil
    }

    /// Moves a whole superset, or a single block, past its neighbouring unit.
    public static func moveUnit(_ blocks: [LogBlock], _ blockId: UUID, _ direction: Int) -> [LogBlock] {
        guard let (mine, other) = neighbours(blocks, blockId, direction) else { return blocks }
        let (first, second) = direction < 0 ? (other, mine) : (mine, other)
        var result = Array(blocks[..<first.lowerBound])
        result += blocks[second]
        result += blocks[first]
        result += blocks[(second.upperBound + 1)...]
        return renumbered(result)
    }
}
