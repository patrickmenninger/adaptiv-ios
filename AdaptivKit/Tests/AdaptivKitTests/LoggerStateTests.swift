import Foundation
import Testing

@testable import AdaptivKit

private let now = moment("2026-12-22T17:10:00Z")

private func temporary() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("adaptiv-logger-\(UUID().uuidString)", isDirectory: true)
}

private func liveView(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> LiveStrengthView {
    let view = try decoded(SessionViewData.self, from: edited("session-live-strength", change))
    guard case .live(.strength(let value)) = view else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not live strength"))
    }
    return value
}

private func liveLog() throws -> SessionLog {
    SessionLog.initial(ServerLogState(try liveView()), now: now)
}

struct SessionLogContextTests {
    private let squat = UUID(uuidString: "b84cc078-dd99-408e-a808-1f1d65afa4cb") ?? UUID()

    @Test func keepsTheUnitNamesAndClockOfTheView() throws {
        let log = try liveLog()
        #expect(log.unit == .kg)
        #expect(log.exercises.map(\.name) == ["Back Squat", "Barbell Row", "Bench Press"])
        #expect(log.exercise(squat)?.defaultRestS == 180)
        #expect(log.info?.title == "Full Body Strength")
        #expect(log.info?.isStrength == true)
        #expect(log.elapsedSeconds(now: now) == 600)
        let read = try JSONDecoder().decode(SessionLog.self, from: JSONEncoder().encode(log))
        #expect(read == log)
    }

    @Test func aUnitChangeInTheProfileDoesNotReadTypedWeightsAnew() throws {
        var log = try liveLog()
        let block = log.blocks[0]
        log.patchRow(block.id, block.rows[1].key) { $0.weight = "102.5" }
        _ = SetLogger.logSet(&log, blockId: block.id, rowKey: block.rows[1].key, now: now)

        let changed = try liveView { view in
            edit(&view, "units") { $0["weight"] = "lb" }
            editEach(&view, "library") { $0["name"] = "Renamed" }
        }
        log.refresh(from: changed)
        #expect(log.unit == .kg)
        #expect(log.exercises.allSatisfy { $0.name == "Renamed" })
        #expect(log.blocks[0].rows[1].weight == "102.5")
        #expect(log.finishLog().blocks[0].sets.map(\.weightKg) == [100, 102.5])
    }

    @Test func togglesPauseFromTheServersStatus() throws {
        var log = try liveLog()
        #expect(!log.isPaused)
        log.togglePause(now: now)
        #expect(log.isPaused && log.elapsedSeconds(now: now.addingTimeInterval(60)) == 600)
        log.togglePause(now: now.addingTimeInterval(60))
        #expect(!log.isPaused && log.events.map(\.event) == [.pause, .resume])
    }
}

struct LoggerStateTests {
    @Test func opensTheFirstUnfinishedExerciseAndHighlightsItsNextSet() throws {
        let log = try liveLog()
        let state = LoggerState(log)
        #expect(state.openKey == .block(log.blocks[0].id))
        #expect(state.highlight?.rowKey == log.blocks[0].rows[1].key)
        #expect(state.name(of: log.blocks[0]) == "Back Squat")
        let superset = state.units[1]
        #expect(state.supersetTitle(superset, isOpen: true) == "Superset A · Round 1 of 2")
        #expect(state.supersetTitle(superset, isOpen: false) == "Superset A · Opens together")
    }

    @Test func aChosenExerciseStaysOpenUntilTheActiveOneChanges() throws {
        var log = try liveLog()
        let choice = LoggerFocus.OpenChoice(
            forActive: LoggerState(log).activeKey, key: LoggerState(log).units[1].key)
        #expect(LoggerState(log, choice: choice).openKey == LoggerState(log).units[1].key)
        for row in log.blocks[0].rows where !row.isLogged { log.logRow(log.blocks[0].id, row.key, now: now) }
        #expect(LoggerState(log, choice: choice).openKey == LoggerState(log).units[1].key)
        #expect(LoggerState(log, choice: choice).activeKey == LoggerState(log).units[1].key)
    }

    @Test func showsTotalsAndTargets() throws {
        var log = try liveLog()
        #expect(LoggerText.exercises(log.stats) == "0 / 3")
        #expect(LoggerText.volume(log.stats, unit: log.unit) == "500 kg")
        log.unlogRow(log.blocks[0].id, log.blocks[0].rows[0].key)
        #expect(LoggerText.volume(log.stats, unit: log.unit) == "—")
        let view = try liveView()
        #expect(LoggerText.target(view.planBlocks[0].sets[0], unit: .kg) == "Target: 5 reps @ 100 kg · RPE 8")
    }
}

struct SessionFinishTests {
    @Test func namesARefusedSetAsItsCardCountsIt() throws {
        var log = try liveLog()
        let block = log.blocks[0]
        log.logRow(block.id, block.rows[2].key, now: now)
        log.patchRow(block.id, block.rows[2].key) { $0.weight = "1200" }
        #expect(throws: SessionFinish.Refusal(message: "Back Squat, set 3: weight must be 0 to 1,000 kg")) {
            try SessionFinish.body(log, outcome: .completed)
        }
    }

    @Test func endingEarlyNeedsAReason() throws {
        let log = try liveLog()
        #expect(throws: SessionFinish.Refusal(message: "Enter a reason.")) {
            try SessionFinish.body(log, outcome: .incomplete, reason: "  ")
        }
        #expect(try SessionFinish.body(log, outcome: .incomplete, reason: " Ill ").reason == "Ill")
        #expect(try SessionFinish.body(log, outcome: .completed, reason: "x").reason == nil)
    }

    @Test func saysWhyAFinishFailed() {
        #expect(SessionFinish.failureMessage(.notSent(.network(code: -1009))) == SessionFinish.retryMessage)
        #expect(SessionFinish.failureMessage(.uncertain(nil)) == SessionFinish.retryMessage)
        let refused = WriteFailure.refused(message: "Set 1 is too heavy.", details: [], issues: [])
        #expect(SessionFinish.failureMessage(refused) == "Set 1 is too heavy.")
        let conflict = WriteFailure.conflict(message: "Not active.", archivedExerciseId: nil)
        #expect(SessionFinish.failureMessage(conflict) == "Not active.")
        #expect(SessionFinish.alreadyFinished(sent: .completed, stored: .known(.completed)) == nil)
        #expect(SessionFinish.alreadyFinished(sent: .completed, stored: .known(.incomplete)) != nil)
    }

    @Test func aLeftoverLogIsSavedOnlyWhenTheFinishedSessionHoldsIt() throws {
        let data = try fixture("session-strength")
        guard case .finishedStrength(let view) = try decoded(SessionViewData.self, from: data) else {
            Issue.record("Not finished")
            return
        }
        var log = SessionLog(
            sessionId: view.session.id, savedAt: Instant(now),
            blocks: view.blocks.map { block in
                LogBlock(
                    id: block.id, exerciseId: block.exerciseId, notes: block.notes ?? "",
                    rows: view.sets.filter { $0.sessionExerciseId == block.id }.map {
                        LogRow(setId: $0.id, loggedAt: $0.completedAt)
                    })
            })
        log.notes = SessionNotesInput(view.session)
        #expect(LeftoverLog.isSaved(log, in: view))
        var changed = log
        changed.deviations = [LogDeviation(kind: .removedSet, reason: "Tired")]
        #expect(!LeftoverLog.isSaved(changed, in: view))
        var noted = log
        noted.notes.notes = "Only here"
        #expect(!LeftoverLog.isSaved(noted, in: view))
        log.addBlocks([logBlock(1, [logRow(11, logged: true)])])
        #expect(!LeftoverLog.isSaved(log, in: view))
        #expect(LeftoverLog.message(log).contains("may not be in it"))
    }
}

struct SessionLogEditorTests {
    private func store(_ directory: URL) -> SessionLogStore { SessionLogStore(directory: directory) }

    @Test func everyEditIsOnDisk() throws {
        let directory = temporary()
        defer { try? FileManager.default.removeItem(at: directory) }
        let shared = store(directory)
        let start = try liveLog()
        try shared.write(start, now: now)
        var editor = SessionLogEditor(store: shared, log: start)
        editor.edit(now: now) { $0.setBlockNote(start.blocks[0].id, "Belt") }
        #expect(!editor.saveFailed)
        guard case .log(let stored) = try store(directory).read(start.sessionId) else {
            Issue.record("No log")
            return
        }
        #expect(stored.blocks[0].notes == "Belt")
    }

    @Test func keepsWhatWasChangedBesideIt() throws {
        let directory = temporary()
        defer { try? FileManager.default.removeItem(at: directory) }
        let shared = store(directory)
        let start = try liveLog()
        try shared.write(start, now: now)
        var editor = SessionLogEditor(store: shared, log: start)
        let row = start.blocks[0].rows[1]
        try shared.update(start.sessionId, now: now) { $0.logRow(start.blocks[0].id, row.key, now: now) }
        editor.edit(now: now) { $0.setBlockNote(start.blocks[0].id, "Belt") }
        #expect(editor.log.row(start.blocks[0].id, row.key)?.isLogged == true)
    }

    @Test func saysWhenItCannotSaveAndRecovers() throws {
        let directory = temporary()
        defer { try? FileManager.default.removeItem(at: directory) }
        // A file where the directory should be.
        try Data("x".utf8).write(to: directory)
        let start = try liveLog()
        var editor = SessionLogEditor(store: store(directory), log: start)
        editor.edit(now: now) { $0.setBlockNote(start.blocks[0].id, "One") }
        #expect(editor.saveFailed && editor.log.blocks[0].notes == "One")
        editor.edit(now: now) { $0.setBlockNote(start.blocks[1].id, "Two") }
        #expect(editor.saveFailed && editor.log.blocks[0].notes == "One")
        try FileManager.default.removeItem(at: directory)
        editor.edit(now: now) { _ in }
        #expect(!editor.saveFailed)
        guard case .log(let stored) = try store(directory).read(start.sessionId) else {
            Issue.record("No log")
            return
        }
        #expect(stored.blocks[0].notes == "One" && stored.blocks[1].notes == "Two")
    }
}
