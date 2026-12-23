import Foundation
import Testing

@testable import AdaptivKit

// Ports of `blocks.test.ts`, `superset.test.ts`, `next-set.test.ts` and `next-set-label.test.ts`.

private let plan = [planBlock(1, exercise: 100, rest: 120, sets: [(31, 5, 100, 8), (32, 5, 100, nil)])]
private let server = [serverBlock(1, exercise: 100, planned: 1, position: 0)]

private func logged(
    _ id: Int, block: Int = 1, exercise: Int = 100, planned: Int? = nil, position: Int = 0, reps: Int = 5
) -> LoggedSet {
    loggedSet(id, block: block, exercise: exercise, planned: planned, position: position, reps: reps)
}

struct SessionBlocksTests {
    @Test func resendsTheStoredKgWhileTheWeightIsUntouched() throws {
        let lb = [planBlock(1, exercise: 100, rest: nil, sets: [(31, 5, 100, nil)])]
        var row = try #require(SessionBlocks.build(server, plan: lb, logged: [], unit: .lb).first?.rows.first)
        #expect(row.weight == "220.5")
        #expect(row.exactKg == 100)
        row.weight = " 220.5 "
        #expect(row.exactKg == 100)
        row.weight = "225"
        #expect(row.exactKg == nil)
        row.weight = "220.5"
        row.loadedWeight = nil
        #expect(row.exactKg == nil)
    }

    @Test func prefillsPlannedSetsFromTheTargets() {
        let block = SessionBlocks.build(server, plan: plan, logged: [], unit: .kg)[0]
        #expect(block.id == u(1) && block.position == 0 && block.restS == 120)
        #expect(block.rows.map(\.reps) == ["5", "5"])
        #expect(block.rows.map(\.weight) == ["100", "100"])
        #expect(block.rows.map(\.rpe) == ["8", ""])
        #expect(block.rows.allSatisfy { $0.setId == nil })
    }

    @Test func usesLoggedValuesAndAppendsExtras() {
        let blocks = SessionBlocks.build(
            server + [serverBlock(2, exercise: 101, planned: nil, position: 1)], plan: plan,
            logged: [
                logged(41, planned: 31, reps: 4), logged(42, position: 2),
                logged(43, block: 2, exercise: 101, position: 1), logged(44, block: 2, exercise: 101),
            ], unit: .kg)
        #expect(blocks.count == 2)
        #expect(blocks[0].rows.map(\.setId) == [u(41), nil, u(42)])
        #expect(blocks[0].rows[0].reps == "4")
        #expect(blocks[1].rows.map(\.setId) == [u(44), u(43)])
    }

    @Test func showsTheSameExerciseTwiceInPositionOrder() {
        let blocks = SessionBlocks.build(
            [
                serverBlock(9, exercise: 101, planned: nil, position: 3),
                serverBlock(8, exercise: 101, planned: nil, position: 2),
            ] + server,
            plan: plan, logged: [logged(45, block: 8, exercise: 101), logged(46, block: 9, exercise: 101)], unit: .kg)
        #expect(blocks.map(\.id) == [u(1), u(8), u(9)])
        #expect(blocks.map { $0.rows.map(\.setId) } == [[nil, nil], [u(45)], [u(46)]])
    }

    @Test func keepsASetOfAnUnknownBlock() {
        let blocks = SessionBlocks.build(server, plan: plan, logged: [logged(47, block: 7, exercise: 103)], unit: .kg)
        #expect(blocks.count == 2)
        #expect(blocks[1].id == u(7) && blocks[1].exerciseId == u(103) && blocks[1].rows[0].setId == u(47))
    }

    @Test func numbersRepeatsOfAnExercise() {
        let numbers = SessionBlocks.occurrenceNumbers([
            logBlock(1, exercise: 1), logBlock(2, exercise: 2), logBlock(3, exercise: 1), logBlock(4, exercise: 1),
        ])
        #expect([1, 2, 3, 4].map { numbers[u($0)] } == [1, 1, 2, 3])
        #expect(SessionBlocks.label("Bench Press", occurrence: 1) == "Bench Press")
        #expect(SessionBlocks.label("Bench Press", occurrence: 2) == "Bench Press · 2")
    }
}

private func keys(_ blocks: [LogBlock]) -> [UUID] { blocks.map(\.id) }

struct SupersetTests {
    private func five() -> [LogBlock] { positioned(logBlock(1), logBlock(2), logBlock(3), logBlock(4), logBlock(5)) }

    @Test func movesMembersNextToTheFirstSelected() {
        let out = Superset.group(five(), [u(4), u(2), u(5)], as: u(90))
        #expect(keys(out) == [u(1), u(2), u(4), u(5), u(3)])
        #expect(out.map(\.supersetId) == [nil, u(90), u(90), u(90), nil])
        #expect(out.map(\.position) == [0, 1, 2, 3, 4])
    }

    @Test func needsTwoExistingBlocks() {
        let blocks = positioned(logBlock(1), logBlock(2))
        #expect(Superset.group(blocks, [u(1)], as: u(90)) == blocks)
        #expect(Superset.group(blocks, [u(1), u(99)], as: u(90)) == blocks)
    }

    @Test func ungroups() {
        let three = positioned(logBlock(1, superset: 90), logBlock(2, superset: 90), logBlock(3, superset: 90))
        #expect(Superset.ungroup(three, u(2)).map(\.supersetId) == [u(90), nil, u(90)])
        let two = positioned(logBlock(1, superset: 90), logBlock(2, superset: 90), logBlock(3))
        #expect(Superset.ungroup(two, u(1)).map(\.supersetId) == [nil, nil, nil])
        let other = positioned(logBlock(1), logBlock(2, superset: 90), logBlock(3, superset: 90))
        #expect(Superset.ungroup(other, u(1)) == other)
        #expect(Superset.ungroup(other, u(99)) == other)
    }

    @Test func labelsByGroupInOrderOfAppearance() {
        let blocks = positioned(
            logBlock(1, superset: 80), logBlock(2, superset: 80), logBlock(3), logBlock(4, superset: 81),
            logBlock(5, superset: 81), logBlock(6, superset: 81))
        let labels = SessionText.supersetLabels(blocks.map { (key: $0.id, position: $0.position, superset: $0.supersetId) })
        #expect([1, 2, 3, 4, 5, 6].map { labels[u($0)] } == ["A1", "A2", nil, "B1", "B2", "B3"])
    }

    @Test func restsAfterTheLastMemberOfARound() {
        let blocks = positioned(logBlock(1, superset: 90), logBlock(2, superset: 90), logBlock(3))
        #expect(!Superset.restsAfter(blocks, blockId: u(1)))
        #expect(Superset.restsAfter(blocks, blockId: u(2)))
        #expect(Superset.restsAfter(blocks, blockId: u(3)))
        #expect(Superset.restsAfter(blocks, blockId: u(99)))
        let unequal = positioned(
            logBlock(1, [logRow(11, logged: true), logRow(12, logged: true), logRow(13, logged: true)], superset: 90),
            logBlock(2, [logRow(21, logged: true), logRow(22)], superset: 90))
        #expect(!Superset.restsAfter(unequal, blockId: u(1), rowKey: u(12)))
        #expect(Superset.restsAfter(unequal, blockId: u(1), rowKey: u(13)))
        #expect(Superset.restsAfter(unequal, blockId: u(2), rowKey: u(21)))
        let done = positioned(
            logBlock(1, [logRow(11, logged: true)], superset: 90), logBlock(2, [logRow(21, logged: true)], superset: 90))
        #expect(Superset.restsAfter(done, blockId: u(1), rowKey: u(11)))
    }

    private func next(_ blocks: [LogBlock], after: Int?, removed: Removals = Removals()) -> [UUID]? {
        Superset.nextInRound(blocks, justLogged: after.map(u), removed: removed).map { [$0.block.id, $0.row.key] }
    }

    @Test func followsTheRound() {
        let first = positioned(
            logBlock(1, [logRow(11, logged: true), logRow(12), logRow(13)], superset: 90),
            logBlock(2, [logRow(21), logRow(22), logRow(23)], superset: 90))
        #expect(next(first, after: 1) == [u(2), u(21)])
        let last = positioned(
            logBlock(1, [logRow(11, logged: true), logRow(12), logRow(13)], superset: 90),
            logBlock(2, [logRow(21, logged: true), logRow(22), logRow(23)], superset: 90))
        #expect(next(last, after: 2) == [u(1), u(12)])
        let skips = positioned(
            logBlock(1, [logRow(11, logged: true), logRow(12)], superset: 90),
            logBlock(2, [logRow(21, logged: true)], superset: 90), logBlock(3, [logRow(31)], superset: 90))
        #expect(next(skips, after: 1) == [u(3), u(31)])
        let removed = positioned(
            logBlock(1, [logRow(11, logged: true), logRow(12)], superset: 90),
            logBlock(2, [logRow(21)], superset: 90, planned: 70), logBlock(3, [logRow(31)], superset: 90))
        #expect(next(removed, after: 1, removed: Removals(exercises: [u(70)])) == [u(3), u(31)])
    }

    @Test func fallsBackToTheNextOpenSet() {
        let wrap = positioned(
            logBlock(1, [logRow(11, logged: true), logRow(12)], superset: 90),
            logBlock(2, [logRow(21, logged: true)], superset: 90))
        #expect(next(wrap, after: 2) == [u(1), u(12)])
        let done = positioned(
            logBlock(1, [logRow(11, logged: true)], superset: 90), logBlock(2, [logRow(21, logged: true)], superset: 90),
            logBlock(3, [logRow(31)]))
        #expect(next(done, after: 2) == [u(3), u(31)])
        let plain = positioned(logBlock(1, [logRow(11, logged: true), logRow(12)]), logBlock(2, [logRow(21)]))
        #expect(next(plain, after: 1) == [u(1), u(12)])
        #expect(next(plain, after: nil) == [u(1), u(12)])
        #expect(next(Array(done.prefix(2)), after: 1) == nil)
    }

    @Test func movesASupersetAsOne() {
        let blocks = positioned(logBlock(1), logBlock(2, superset: 90), logBlock(3, superset: 90), logBlock(4))
        #expect(keys(Superset.moveUnit(blocks, u(2), -1)) == [u(2), u(3), u(1), u(4)])
        #expect(keys(Superset.moveUnit(blocks, u(3), 1)) == [u(1), u(4), u(2), u(3)])
        #expect(keys(Superset.moveUnit(blocks, u(1), 1)) == [u(2), u(3), u(1), u(4)])
        #expect(keys(Superset.moveUnit(blocks, u(4), -1)) == [u(1), u(4), u(2), u(3)])
        #expect(Superset.moveUnit(blocks, u(1), -1) == blocks)
        #expect(Superset.moveUnit(blocks, u(3), 1).map(\.position) == [0, 1, 2, 3])
        #expect(!Superset.canMoveUnit(blocks, u(1), -1))
        #expect(Superset.canMoveUnit(blocks, u(2), 1))
        #expect(!Superset.canMoveUnit(blocks, u(4), 1))
    }
}

struct NextSetTests {
    @Test func skipsLoggedAndRemovedRows() {
        let block = logBlock(1, [logRow(11, logged: true), logRow(12, planned: 62), logRow(13, planned: 63)])
        #expect(NextSet.openRows(block, removed: Removals(sets: [u(62)])).map(\.key) == [u(13)])
        let removed = logBlock(1, [logRow(11, planned: 61)], planned: 70)
        #expect(NextSet.openRows(removed, removed: Removals(exercises: [u(70)])).isEmpty)
    }

    private func open(_ blocks: [LogBlock], removed: Removals = Removals(), prefer: Int? = nil) -> UUID? {
        NextSet.open(blocks, removed: removed, prefer: prefer.map(u))?.row.key
    }

    @Test func keepsTheBlockLastLoggedInWhileItHasOpenRows() {
        let blocks = [
            logBlock(1, [logRow(11)]), logBlock(2, [logRow(21, logged: true), logRow(22)]),
            logBlock(3, [logRow(31, logged: true)]),
        ]
        #expect(open(blocks) == u(11))
        #expect(open(blocks, prefer: 2) == u(22))
        #expect(open(blocks, prefer: 3) == u(11))
        #expect(open(blocks, prefer: 99) == u(11))
        let removed = [logBlock(1, [logRow(11, planned: 61)]), logBlock(2, [logRow(21)])]
        #expect(open(removed, removed: Removals(sets: [u(61)])) == u(21))
        #expect(open([logBlock(1, [logRow(11, logged: true)])]) == nil)
        #expect(open([]) == nil)
    }

    private func label(_ blocks: [LogBlock], after: Int?, removed: Removals = Removals()) -> String {
        let names = [u(1001): "Bench Press", u(1002): "Row", u(1003): "Squat"]
        return NextSet.label(blocks, justLogged: after.map(u), removed: removed) { names[$0.exerciseId] ?? "?" }
    }

    @Test func labelsTheNextSet() {
        let same = [logBlock(1, [logRow(11, logged: true), logRow(12, logged: true), logRow(13), logRow(14)], exercise: 1001)]
        #expect(label(same, after: 1) == "Bench Press · Set 3 of 4")
        let following = [
            logBlock(1, [logRow(11, logged: true), logRow(12, logged: true)], exercise: 1001),
            logBlock(2, [logRow(21), logRow(22)], exercise: 1003),
        ]
        #expect(label(following, after: 1) == "Squat · Set 1 of 2")
        let round1 = [
            logBlock(1, [logRow(11, logged: true), logRow(12)], superset: 90, exercise: 1001),
            logBlock(2, [logRow(21), logRow(22)], superset: 90, exercise: 1002),
        ]
        #expect(label(round1, after: 1) == "Row · Set 1 of 2")
        let round2 = [
            logBlock(1, [logRow(11, logged: true), logRow(12)], superset: 90, exercise: 1001),
            logBlock(2, [logRow(21, logged: true), logRow(22)], superset: 90, exercise: 1002),
        ]
        #expect(label(round2, after: 2) == "Bench Press · Set 2 of 2")
    }

    @Test func countsRemovedSetsInTheTotalAndNumbersRepeatedCards() {
        let sets = [logBlock(1, [logRow(11, logged: true), logRow(12, planned: 62), logRow(13)], exercise: 1001)]
        #expect(label(sets, after: 1, removed: Removals(sets: [u(62)])) == "Bench Press · Set 3 of 3")
        let exercise = [
            logBlock(1, [logRow(11, logged: true)], exercise: 1001), logBlock(2, [logRow(21)], exercise: 1002, planned: 72),
            logBlock(3, [logRow(31)], exercise: 1003),
        ]
        #expect(label(exercise, after: 1, removed: Removals(exercises: [u(72)])) == "Squat · Set 1 of 1")
        let repeated = [
            logBlock(1, [logRow(11, logged: true)], exercise: 1001),
            logBlock(2, [logRow(21), logRow(22)], exercise: 1001),
        ]
        #expect(label(repeated, after: 1) == "Bench Press · 2 · Set 1 of 2")
        let done = [
            logBlock(1, [logRow(11, logged: true)], exercise: 1001), logBlock(2, [logRow(21, planned: 61)], exercise: 1002),
        ]
        #expect(label(done, after: 1, removed: Removals(sets: [u(61)])) == "")
        #expect(label([], after: nil) == "")
    }
}
