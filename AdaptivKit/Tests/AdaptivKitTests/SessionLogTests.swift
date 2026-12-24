import Foundation
import Testing

@testable import AdaptivKit

// Port of `local-log.test.ts`. The 48-hour expiry is not ported.

private let now = moment("2026-11-03T12:00:00Z")
private let start = moment("2026-11-03T10:00:00Z")
private func minute(_ n: Int) -> Date { start.addingTimeInterval(Double(n) * 60) }

private let plan = planBlock(20, exercise: 100, rest: 120, sets: [(30, 5, 100, nil), (31, 5, 100, 8)])
private let blocks = [serverBlock(10, exercise: 100, planned: 20, position: 0)]

private func server(
    blocks server: [SessionBlock] = blocks, plan planned: [LivePlanBlock] = [plan], logged: [LoggedSet] = [],
    exerciseNotes: [UUID: String] = [:], deviations: [Deviation] = [], unit: WeightUnit = .kg
) -> ServerLogState {
    ServerLogState(
        sessionId: u(1), blocks: server, plan: planned, logged: logged, exerciseNotes: exerciseNotes,
        deviations: deviations, unit: unit)
}

private func initial() -> SessionLog { SessionLog.initial(server(), now: now) }

/// The log after a change.
private func changed(_ log: SessionLog, _ change: (inout SessionLog) -> Void) -> SessionLog {
    var copy = log
    change(&copy)
    return copy
}

private func firstRow(_ log: SessionLog, _ block: Int = 0, _ row: Int = 0) -> LogRow { log.blocks[block].rows[row] }

struct SessionLogInitialTests {
    @Test func buildsBlocksFromThePlanWithOpenRows() {
        let log = initial()
        #expect(log.sessionId == u(1))
        #expect(log.events.isEmpty && log.rest.isEmpty && log.deviations.isEmpty && log.steps == nil)
        #expect(log.blocks.map(\.id) == [u(10)])
        #expect(log.blocks[0].supersetId == nil)
        #expect(log.blocks[0].notes == "")
        #expect(log.blocks[0].rows.map(\.plannedSetId) == [u(30), u(31)])
        #expect(log.blocks[0].rows.allSatisfy { $0.setId == nil && $0.loggedAt == nil })
    }

    @Test func keepsServerSetsAsLoggedRowsWithTheirStoredTime() {
        let log = SessionLog.initial(
            server(logged: [
                loggedSet(40, planned: 30, reps: 6, kg: 102.5), loggedSet(41, position: 1, reps: 6, kg: 102.5),
            ]),
            now: now)
        let rows = log.blocks[0].rows
        #expect(rows[0].setId == u(40))
        #expect(rows[0].loggedAt == Instant("2026-11-03T10:20:00Z"))
        #expect(rows[0].reps == "6" && rows[0].weight == "102.5")
        #expect(rows[1].loggedAt == nil)
        #expect(rows[2].setId == u(41))
    }

    @Test func carriesSupersetNotesAndKnownChangesOnly() {
        let deviations: [Deviation] = [
            decodedJSON(["id": u(50).wire, "kind": "other", "reason": "r", "details": [String: Any]()]),
            decodedJSON(["id": u(51).wire, "kind": "bogus", "details": [String: Any]()]),
        ]
        let log = SessionLog.initial(
            server(
                blocks: [serverBlock(10, exercise: 100, planned: 20, position: 0, superset: 60, notes: "slow")],
                deviations: deviations),
            now: now)
        #expect(log.blocks[0].supersetId == u(60) && log.blocks[0].notes == "slow")
        #expect(log.deviations == [LogDeviation(id: u(50), kind: .other, reason: "r")])
    }

    @Test func supportsCardio() {
        #expect(SessionLog.initial(server(blocks: [], plan: []), now: now).blocks.isEmpty)
    }

    @Test func prefillsTheExerciseNoteWithoutOverridingTheBlocksOwn() {
        let prefill = [u(100): "Seat at 4"]
        var log = SessionLog.initial(server(exerciseNotes: prefill), now: now)
        #expect(log.blocks[0].notes == "Seat at 4")
        let own = [serverBlock(10, exercise: 100, planned: 20, position: 0, notes: "Mine")]
        #expect(SessionLog.initial(server(blocks: own, exerciseNotes: prefill), now: now).blocks[0].notes == "Mine")
        #expect(log.finishLog().blocks[0].notes == "Seat at 4")
        log.setBlockNote(u(10), "  ")
        #expect(log.finishLog().blocks[0].notes == nil)
    }
}

struct SessionLogCodingTests {
    private func coded(_ log: SessionLog) throws -> SessionLog {
        try JSONDecoder().decode(SessionLog.self, from: JSONEncoder().encode(log))
    }

    private func object(_ log: SessionLog) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? [String: Any])
    }

    private func decodes(_ object: [String: Any]) throws -> SessionLog? {
        try? JSONDecoder().decode(SessionLog.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private var step: DraftStep {
        DraftStep(
            key: u(700), rowId: u(200), stepType: .known(.repeat), repeatCount: "3",
            children: [
                DraftStep(
                    key: u(701), stepType: .known(.active), duration: "3:00", notes: "n",
                    targets: [DraftTarget(key: u(702), metric: .known(.hrZone), low: "2", high: "3")])
            ])
    }

    @Test func roundTrips() throws {
        var log = initial()
        log.logRow(u(10), u(30), setId: u(70), now: start.addingTimeInterval(0.123456))
        log.setRest(u(10), seconds: 60)
        log.addDeviation(LogDeviation(id: u(50), kind: .other, details: ["a": .number(1), "b": .null]))
        log.pause(now: minute(1), serverStatus: .inProgress)
        log.restTimer = RestTimer(endsAtMs: 1_000, total: 90, blockId: u(10), rowKey: u(30), name: "Squat", next: "x")
        log.steps = [step]
        log.lastBlockId = u(10)
        log.startedHere = true
        #expect(try coded(log) == log)
    }

    @Test func refusesBadInput() throws {
        let good = try object(initial())
        func with(_ key: String, _ value: Any) -> [String: Any] {
            var copy = good
            copy[key] = value
            return copy
        }
        let bad: [[String: Any]] = [
            [:], with("v", 2), with("blocks", "x"), with("blocks", [["id": 1]]),
            with("events", [["event": "stop", "at": "2026-11-03T10:00:00Z"]]),
            with("events", [["event": "pause", "at": "nope"]]), with("notes", NSNull()),
            with("deviations", [["id": u(1).wire, "kind": "bogus", "details": [String: Any]()]]),
            with("savedAt", "now"),
        ]
        for value in bad { #expect(try decodes(value) == nil) }
    }

    @Test func keepsTheLogWhenStepsRestOrTimerAreInvalid() throws {
        var log = initial()
        log.logRow(u(10), u(30), setId: u(70), now: start)
        var broken = try object(log)
        broken["steps"] = [["key": 1]]
        broken["restTimer"] = ["endsAt": "x", "total": 5]
        broken["rest"] = [u(10).wire: "x", u(11).wire: 5000, "junk": 5]
        var expected = log
        expected.rest = [u(11): 3600]
        // Steps that cannot be read are remembered, so that Finish does not send the plan's in their place.
        expected.stepsUnreadable = true
        #expect(try decodes(broken) == expected)
    }

    @Test func aStrengthLogNeverSendsSteps() {
        var log = initial()
        #expect(log.finishLog(steps: []).steps == nil)
        log.steps = [step]
        #expect(log.finishLog().steps == nil)
        #expect(log.finishLog(steps: []).steps == [])
    }
}

struct SessionLogUpdateTests {
    private func extra(_ key: Int) -> LogRow { LogRow(key: u(key), reps: "5") }

    @Test func logsUnlogsAndToggles() {
        let base = initial()
        let logged = changed(base) { $0.logRow(u(10), u(30), setId: u(70), now: start) }
        #expect(firstRow(logged).setId == u(70) && firstRow(logged).loggedAt == Instant(start))
        let unlogged = changed(logged) { $0.unlogRow(u(10), u(30)) }
        #expect(firstRow(unlogged).setId == nil && firstRow(unlogged).loggedAt == nil)
        #expect(firstRow(unlogged).reps == "5")
        let on = changed(base) { $0.toggleLogged(u(10), u(30), setId: u(71), now: start) }
        #expect(firstRow(on).setId == u(71))
        let off = changed(logged) { $0.toggleLogged(u(10), u(30), setId: u(72), now: start) }
        #expect(firstRow(off).loggedAt == nil)
        #expect(changed(base) { $0.toggleLogged(u(10), u(999), setId: u(72), now: start) } == base)
    }

    @Test func patchesAddsAndRemovesRows() {
        let base = initial()
        #expect(firstRow(changed(base) { $0.patchRow(u(10), u(30)) { $0.weight = "105" } }).weight == "105")
        var added = changed(base) { $0.addRow(u(10), extra(80)) }
        #expect(added.blocks[0].rows.map(\.key) == [u(30), u(31), u(80)])
        added.removeRow(u(10), u(80))
        #expect(added.blocks[0].rows.count == 2)
        added.addExtraRow(u(10), key: u(81))
        #expect(added.blocks[0].rows.last == LogRow(key: u(81), reps: "5", weight: "100"))
    }

    @Test func addsRemovesAndMovesBlocks() {
        let base = initial()
        let three = changed(base) { $0.addBlocks([logBlock(11, position: 99), logBlock(12, position: 99)]) }
        #expect(three.blocks.map(\.id) == [u(10), u(11), u(12)])
        #expect(three.blocks.map(\.position) == [0, 1, 2])
        #expect(changed(three) { $0.moveBlock(u(12), by: -1) }.blocks.map(\.id) == [u(10), u(12), u(11)])
        #expect(changed(three) { $0.moveBlock(u(10), by: -1) } == three)
        #expect(changed(three) { $0.moveBlock(u(12), by: 1) } == three)
        let removed = changed(three) {
            $0.setRest(u(11), seconds: 30)
            $0.removeBlock(u(11))
        }
        #expect(removed.blocks.map(\.id) == [u(10), u(12)])
        #expect(removed.blocks.map(\.position) == [0, 1])
        #expect(removed.rest.isEmpty)
    }

    @Test func clearsTheMarkOfAMemberLeftAlone() {
        var log = changed(initial()) {
            $0.addBlocks([logBlock(11, superset: 60), logBlock(12, superset: 60), logBlock(13, superset: 60)])
        }
        log.removeBlock(u(13))
        #expect(log.blocks.filter { $0.supersetId == u(60) }.count == 2)
        log.removeBlock(u(12))
        #expect(log.blocks.allSatisfy { $0.supersetId == nil })
    }

    @Test func setsChangesNotesAndRest() {
        var log = initial()
        log.addDeviation(LogDeviation(id: u(50), kind: .other, reason: "r"))
        log.removeDeviation(u(50))
        #expect(log.deviations.isEmpty)
        log.setBlockNote(u(10), "note")
        #expect(log.blocks[0].notes == "note")
        log.setRest(u(10), seconds: 99999)
        #expect(log.rest == [u(10): 3600])
        log.setRest(u(10), seconds: nil)
        #expect(log.rest.isEmpty)
    }

    @Test func aNoteBelongsToTheExerciseNotTheCard() {
        var log = changed(initial()) {
            $0.addBlocks([logBlock(11, exercise: 100, notes: "old"), logBlock(12, exercise: 101, notes: "other")])
        }
        let same = log
        log.setBlockNote(u(999), "x")
        #expect(log == same)
        log.setBlockNote(u(10), "new text")
        #expect(log.blocks.map(\.notes) == ["new text", "new text", "other"])
    }
}

struct SessionLogPauseTests {
    private let serverEvents: [SessionEvent] = [decodedJSON(["event": "start", "at": "2026-11-03T10:00:00Z"])]

    @Test func alternatesFromTheServerStatus() {
        let base = initial()
        #expect(!base.isPaused(serverStatus: .inProgress))
        #expect(base.isPaused(serverStatus: .paused))
        #expect(changed(base) { $0.resume(now: minute(1), serverStatus: .inProgress) } == base)
        let paused = changed(base) { $0.pause(now: minute(10), serverStatus: .inProgress) }
        #expect(paused.isPaused(serverStatus: .inProgress))
        #expect(changed(paused) { $0.pause(now: minute(11), serverStatus: .inProgress) } == paused)
        let resumed = changed(paused) { $0.resume(now: minute(20), serverStatus: .inProgress) }
        #expect(resumed.events.map(\.event) == [.pause, .resume])
        #expect(!resumed.isPaused(serverStatus: .inProgress))
        #expect(changed(base) { $0.pause(now: minute(1), serverStatus: .paused) } == base)
        let fromPaused = changed(base) { $0.resume(now: minute(1), serverStatus: .paused) }
        #expect(fromPaused.events == [LogEvent(event: .resume, at: Instant(minute(1)))])
    }

    @Test func countsServerAndLocalEventsTogether() {
        let base = initial()
        let paused = changed(base) { $0.pause(now: minute(10), serverStatus: .inProgress) }
        let resumed = changed(paused) { $0.resume(now: minute(20), serverStatus: .inProgress) }
        #expect(resumed.activeSeconds(serverEvents, now: minute(30)) == 20 * 60)
        #expect(paused.activeSeconds(serverEvents, now: minute(30)) == 10 * 60)
        #expect(base.activeSeconds(serverEvents, now: minute(30)) == 30 * 60)
        #expect(base.activeSeconds(serverEvents, now: nil) == 0)
        #expect(paused.activeSeconds(serverEvents, now: nil) == 10 * 60)
        let server: [SessionEvent] =
            serverEvents + [decodedJSON(["event": "pause", "at": "2026-11-03T10:05:00Z"])]
        let later = changed(base) { $0.resume(now: minute(15), serverStatus: .paused) }
        #expect(later.activeSeconds(server, now: minute(25)) == 15 * 60)
    }
}

struct SessionLogFinishPayloadTests {
    private let at1 = moment("2026-11-03T10:10:00Z")
    private let at2 = moment("2026-11-03T10:15:00Z")

    @Test func emitsOnlyLoggedRowsInOrderWithKgWeights() {
        var log = SessionLog.initial(server(unit: .lb), now: now)
        log.logRow(u(10), u(31), setId: u(71), now: at2)
        log.logRow(u(10), u(30), setId: u(70), now: at1)
        log.addRow(u(10), LogRow(key: u(80), setId: u(72), reps: "10", weight: "225", loggedAt: Instant(at2)))
        log.addRow(u(10), LogRow(key: u(81), reps: "10"))
        log.addBlocks([logBlock(11, exercise: 101, notes: "  felt good  ")])
        log.notes = SessionNotesInput(feeling: 4, notes: "  hello  ")
        let sent = log.finishLog()
        #expect(sent.blocks.map(\.id) == [u(10), u(11)])
        #expect(sent.blocks.map(\.position) == [0, 1])
        #expect(sent.blocks[0].sets.map(\.id) == [u(70), u(71), u(72)])
        #expect(sent.blocks[0].sets.map(\.position) == [0, 1, 2])
        #expect(sent.blocks[0].sets.map(\.plannedSetId) == [u(30), u(31), nil])
        // Untouched loaded weight: exact kg.
        #expect(sent.blocks[0].sets[0].weightKg == 100 && sent.blocks[0].sets[0].rpe == nil)
        #expect(sent.blocks[0].sets[0].completedAt == Instant(at1))
        #expect(sent.blocks[0].sets[1].rpe == 8 && sent.blocks[0].sets[1].weightKg == 100)
        #expect(sent.blocks[0].sets[2].reps == 10 && sent.blocks[0].sets[2].weightKg == 102.06)
        #expect(sent.blocks[0].notes == nil)
        #expect(sent.blocks[1].notes == "felt good" && sent.blocks[1].sets.isEmpty)
        #expect(sent.notes == SessionNotesInput(feeling: 4, notes: "hello"))
        #expect(FinishCheck.problems(sent).isEmpty)
    }

    @Test func convertsAnEditedWeightAndKeepsEventsAndChanges() {
        var log = initial()
        log.logRow(u(10), u(30), setId: u(70), now: at1)
        log.patchRow(u(10), u(30)) { $0.weight = "102,5" }
        log.addDeviation(LogDeviation(id: u(50), kind: .other, reason: "  "))
        log.pause(now: at1, serverStatus: .inProgress)
        log.resume(now: at2, serverStatus: .inProgress)
        let sent = log.finishLog()
        #expect(sent.blocks[0].sets[0].weightKg == 102.5)
        #expect(sent.deviations[0].reason == nil)
        #expect(sent.events == [LogEvent(event: .pause, at: Instant(at1)), LogEvent(event: .resume, at: Instant(at2))])
    }

    @Test func sendsAnEmptyCardioLog() {
        let sent = SessionLog.initial(server(blocks: [], plan: []), now: now).finishLog()
        #expect(sent == FinishLog())
    }

    @Test func leavesUnreadableNumbersToTheCheck() {
        var log = initial()
        log.logRow(u(10), u(30), setId: u(70), now: at1)
        log.patchRow(u(10), u(30)) { $0.reps = "abc" }
        #expect(!FinishCheck.problems(log.finishLog()).isEmpty)
    }

    /// Not in the web app, which sends 0 reps.
    @Test func clearedRepsOfALoggedSetAreRefusedNotSentAsZero() {
        let log = SessionLog(
            sessionId: u(1), savedAt: Instant(logging: moment("2026-11-03T10:00:00Z")),
            blocks: [logBlock(1, [logRow(11, logged: true, reps: " ", weight: "80")])])
        #expect(
            FinishCheck.message(log.finishLog(), unit: .kg)
                == "Exercise 1, set 1: reps must be a whole number from 0 to 1000")
    }

    @Test func aGroupedLogStaysValid() {
        var log = initial()
        log.addBlocks([logBlock(11, exercise: 101), logBlock(12, exercise: 102)])
        log.createSuperset([u(10), u(12)], id: u(90))
        let sent = log.finishLog()
        #expect(sent.blocks.map(\.id) == [u(10), u(12), u(11)])
        #expect(sent.blocks.map(\.supersetId) == [u(90), u(90), nil])
        #expect(FinishCheck.problems(sent).isEmpty)
        log.removeFromSuperset(u(12))
        #expect(log.finishLog().blocks.allSatisfy { $0.supersetId == nil })
        #expect(FinishCheck.problems(log.finishLog()).isEmpty)
    }

    @Test func aTwoMemberSupersetDissolvesAndAGroupMovesTogether() {
        var log = initial()
        log.addBlocks([logBlock(11, exercise: 101), logBlock(12, exercise: 102)])
        log.createSuperset([u(11), u(12)], id: u(90))
        #expect(log.blocks.map(\.id) == [u(10), u(11), u(12)])
        log.moveBlock(u(10), by: 1)
        #expect(log.blocks.map(\.id) == [u(11), u(12), u(10)])
        #expect(FinishCheck.problems(log.finishLog()).isEmpty)
        log.removeBlock(u(11))
        #expect(log.blocks.map(\.supersetId) == [nil, nil])
    }
}

struct SessionLogReplaceTests {
    private let newExercise = u(200)
    private let newBlock = u(201)
    private let rowKey = u(202)
    private let change = u(203)

    private func base() -> SessionLog {
        changed(initial()) { $0.addBlocks([logBlock(11, exercise: 111), logBlock(12, exercise: 112)]) }
    }

    @discardableResult
    private func replace(_ log: inout SessionLog, _ block: UUID = u(10), reason: String = "  machine busy  ") -> Bool {
        log.replacePlannedBlock(
            block, with: newExercise, reason: reason, note: "saved note", newBlockId: newBlock, rowKey: rowKey,
            deviationId: change)
    }

    private var details: [String: JSONValue] {
        ["replaced_by_exercise_id": .string(newExercise.wire), "replacement_block_id": .string(newBlock.wire)]
    }

    @Test func recordsOneChangeAndInsertsTheNewBlockAfterTheOld() {
        var before = base()
        before.logRow(u(10), u(30), setId: u(70), now: start)
        var log = before
        let applied9 = replace(&log)
        #expect(applied9)
        #expect(
            log.deviations == [
                LogDeviation(
                    id: change, kind: .removedExercise, plannedExerciseId: u(20), reason: "machine busy",
                    details: details)
            ])
        #expect(log.blocks.map(\.id) == [u(10), newBlock, u(11), u(12)])
        #expect(log.blocks.map(\.position) == [0, 1, 2, 3])
        #expect(
            log.blocks[1]
                == LogBlock(
                    id: newBlock, position: 1, exerciseId: newExercise, notes: "saved note",
                    rows: [LogRow(key: rowKey)]))
        #expect(log.blocks[0] == before.blocks[0])
    }

    @Test func givesTheNewBlockTheOldSuperset() {
        var log = base()
        log.createSuperset([u(10), u(11)], id: u(90))
        replace(&log)
        #expect(log.blocks.map(\.supersetId) == [u(90), u(90), u(90), nil])
        log.logRow(u(10), u(30), setId: u(70), now: start)
        let sent = log.finishLog()
        #expect(sent.deviations[0].details == details)
        #expect(FinishCheck.problems(sent).isEmpty)
    }

    @Test func refusesWithoutChangingAnything() {
        let before = base()
        for (block, reason) in [
            (u(10), ""), (u(10), "   "), (u(10), String(repeating: "x", count: 1001)), (u(11), "r"), (u(999), "r"),
        ] {
            var log = before
            let applied10 = replace(&log, block, reason: reason)
            #expect(!applied10)
            #expect(log == before)
        }
        var long = before
        let applied11 = replace(&long, reason: String(repeating: "x", count: 1000))
        #expect(applied11)
        var once = before
        replace(&once)
        let afterOnce = once
        let applied12 = replace(&once)
        #expect(!applied12)
        #expect(once == afterOnce)
        var removed = before
        removed.addDeviation(LogDeviation(id: u(212), kind: .removedExercise, plannedExerciseId: u(20), reason: "r"))
        let applied13 = replace(&removed)
        #expect(!applied13)
    }

    @Test func replacesAnAddedBlockInPlaceWithoutLoggedSets() {
        var log = changed(initial()) {
            $0.addBlocks([logBlock(11, [LogRow(key: u(80))]), logBlock(12)])
        }
        log.createSuperset([u(11), u(12)], id: u(90))
        log.setRest(u(11), seconds: 45)
        let applied1 = log.replaceAddedBlock(u(11), with: newExercise, note: "saved note", newBlockId: newBlock, rowKey: rowKey)
        #expect(applied1)
        #expect(log.blocks.map(\.id) == [u(10), newBlock, u(12)])
        #expect(log.blocks.map(\.supersetId) == [nil, u(90), u(90)])
        #expect(log.blocks[1].exerciseId == newExercise && log.blocks[1].notes == "saved note")
        #expect(log.blocks[1].rows == [LogRow(key: rowKey)])
        #expect(log.rest.isEmpty && log.deviations.isEmpty)
    }

    @Test func keepsLoggedRowsOnTheOldAddedBlock() {
        var log = changed(initial()) {
            $0.addBlocks([logBlock(11, [logRow(80, logged: true), logRow(81)]), logBlock(12)])
        }
        log.replaceAddedBlock(u(11), with: newExercise, newBlockId: newBlock, rowKey: rowKey)
        #expect(log.blocks.map(\.id) == [u(10), u(11), newBlock, u(12)])
        #expect(log.blocks[1].rows.map(\.key) == [u(80)])
        #expect(log.blocks[2].rows.count == 1)
        #expect(log.deviations.isEmpty)
        let before = log
        let applied2 = log.replaceAddedBlock(u(10), with: newExercise)
        #expect(!applied2)
        let applied3 = log.replaceAddedBlock(u(999), with: newExercise)
        #expect(!applied3)
        #expect(log == before)
    }

    @Test func undoRemovesTheChangeAndTheBlock() {
        var log = base()
        replace(&log)
        let applied4 = log.undoReplace(change)
        #expect(applied4)
        #expect(log.deviations.isEmpty && log.blocks == base().blocks)

        var grouped = base()
        grouped.createSuperset([u(10), u(11)], id: u(90))
        replace(&grouped)
        var left = grouped
        grouped.undoReplace(change)
        #expect(grouped.blocks.map(\.supersetId) == [u(90), u(90), nil])
        left.removeBlock(u(11))
        left.undoReplace(change)
        #expect(left.blocks.map(\.supersetId) == [nil, nil])
    }

    @Test func undoNeedsAReplaceChange() {
        var log = base()
        replace(&log)
        let before = log
        let applied5 = log.undoReplace(u(999))
        #expect(!applied5)
        #expect(log == before)
        log.addDeviation(LogDeviation(id: u(220), kind: .removedExercise, plannedExerciseId: u(20), reason: "r"))
        log.addDeviation(
            LogDeviation(id: u(221), kind: .other, details: ["replacement_block_id": .string(u(11).wire)]))
        let applied6 = log.undoReplace(u(220))
        #expect(!applied6)
        let applied7 = log.undoReplace(u(221))
        #expect(!applied7)
        log.removeBlock(newBlock)
        let applied8 = log.undoReplace(change)
        #expect(applied8)
        #expect(!log.deviations.contains { $0.id == change })
    }
}
