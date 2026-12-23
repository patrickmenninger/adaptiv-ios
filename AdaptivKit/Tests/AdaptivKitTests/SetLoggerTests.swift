import Foundation
import Testing

@testable import AdaptivKit

/// Ticking a set, following `toggleRow` of the web app's logger.
struct SetLoggerTests {
    private let now = moment("2026-11-03T10:00:00Z")
    private var nowMs: Double { now.timeIntervalSince1970 * 1000 }

    private var library: [PickerExercise] {
        [(1001, "Bench Press", 150), (1002, "Row", 120)].map { id, name, rest in
            decodedJSON(["id": u(id).wire, "name": name, "category": "strength", "default_rest_s": rest])
        }
    }

    private func log(_ blocks: [LogBlock], unit: WeightUnit = .kg) -> SessionLog {
        SessionLog(
            sessionId: u(1), savedAt: Instant(now), unit: unit, exercises: library.map(LogExercise.init),
            blocks: blocks)
    }

    private func tick(_ log: inout SessionLog, _ block: Int, _ row: Int) -> SetLogger.Outcome {
        SetLogger.logSet(&log, blockId: u(block), rowKey: u(row), setId: u(70), now: now)
    }

    private func row(_ key: Int, _ reps: String = "5", _ weight: String = "100", _ rpe: String = "") -> LogRow {
        logRow(key, reps: reps, weight: weight, rpe: rpe)
    }

    @Test func logsTheNamedRowAndStartsTheRest() throws {
        var value = log([logBlock(1, [row(11), row(12)], exercise: 1001)])
        let expected = RestTimer(
            endsAtMs: nowMs + 150_000, total: 150, blockId: u(1), rowKey: u(12), name: "Bench Press",
            next: "Bench Press · Set 1 of 2")
        let outcome = tick(&value, 1, 12)
        #expect(
            outcome
                == .logged(.init(rest: expected, nextLabel: "Bench Press · Set 1 of 2", unitFinished: false)))
        #expect(value.restTimer == expected)
        #expect(value.lastBlockId == u(1))
        let logged = try #require(value.row(u(1), u(12)))
        #expect(logged.setId == u(70) && logged.loggedAt == Instant(now))
        #expect(value.row(u(1), u(11))?.isLogged == false)
    }

    @Test func loggingALoggedRowChangesNothing() {
        var value = log([logBlock(1, [row(11), row(12)], exercise: 1001)])
        _ = tick(&value, 1, 11)
        let before = value
        let later = SetLogger.logSet(
            &value, blockId: u(1), rowKey: u(11), setId: u(71), now: now.addingTimeInterval(30))
        #expect(later == .alreadyLogged)
        #expect(value == before)
    }

    @Test func refusesValuesThatCannotBeSaved() {
        let cases: [(LogRow, String)] = [
            (row(11, ""), "Reps must be a whole number from 0 to 1000."),
            (row(11, "5.5"), "Reps must be a whole number from 0 to 1000."),
            (row(11, "1001"), "Reps must be a whole number from 0 to 1000."),
            (row(11, "5", "1001"), "Weight must be 0 to 1,000 kg"),
            (row(11, "5", "-1"), "Weight must be 0 to 1,000 kg"),
            (row(11, "5", "abc"), "Weight must be 0 to 1,000 kg"),
            (row(11, "5", "100", "7.3"), "RPE must be 1 to 10 in steps of 0.5."),
        ]
        for (bad, message) in cases {
            var value = log([logBlock(1, [bad], exercise: 1001)])
            let before = value
            #expect(tick(&value, 1, 11) == .refused(message))
            #expect(value == before)
        }
    }

    @Test func acceptsBodyweightZeroRepsAndACommaDecimal() throws {
        #expect(try SetLogger.validate(row(1, "0", ""), unit: .kg) == SetValues(reps: 0, weight: nil, rpe: nil))
        #expect(
            try SetLogger.validate(row(1, "8", "22,5", "8,5"), unit: .kg)
                == SetValues(reps: 8, weight: 22.5, rpe: 8.5))
    }

    @Test func doesNothingForAMissingOrRemovedRow() {
        var value = log([logBlock(1, [logRow(11, planned: 61, reps: "5")], exercise: 1001, planned: 71)])
        #expect(tick(&value, 1, 99) == .notFound)
        #expect(tick(&value, 9, 11) == .notFound)
        value.addDeviation(LogDeviation(id: u(50), kind: .removedSet, plannedSetId: u(61)))
        let before = value
        #expect(tick(&value, 1, 11) == .notFound)
        #expect(value == before)
    }

    @Test func restsOnlyAfterTheRoundInASuperset() {
        var value = log([
            logBlock(1, [row(11), row(12)], superset: 90, exercise: 1001),
            logBlock(2, [row(21), row(22)], superset: 90, exercise: 1002),
        ])
        let earlier = RestTimer(endsAtMs: 1, total: 1)
        value.restTimer = earlier
        #expect(tick(&value, 1, 11) == .logged(.init(rest: nil, nextLabel: "Row · Set 1 of 2", unitFinished: false)))
        // Mid-round the running timer is left alone.
        #expect(value.restTimer == earlier)
        _ = tick(&value, 2, 21)
        #expect(value.restTimer?.total == 120)
        #expect(value.restTimer?.next == "Bench Press · Set 2 of 2")
    }

    @Test func restOffClearsTheTimerAndTheLastSetFinishesTheUnit() {
        var value = log([logBlock(1, [row(11)], exercise: 1001)])
        value.setRest(u(1), seconds: 0)
        value.restTimer = RestTimer(endsAtMs: 1, total: 1)
        #expect(tick(&value, 1, 11) == .logged(.init(rest: nil, nextLabel: "", unitFinished: true)))
        #expect(value.restTimer == nil)
    }

    /// The weight is checked and sent in the unit it was typed in.
    @Test func readsWeightsInTheLogsUnit() {
        var pounds = log([logBlock(1, [row(11, "5", "2000")], exercise: 1001)], unit: .lb)
        guard case .logged = tick(&pounds, 1, 11) else {
            Issue.record("Not logged")
            return
        }
        #expect(pounds.finishLog().blocks[0].sets[0].weightKg == 907.18)
        var kilos = log([logBlock(1, [row(11, "5", "2000")], exercise: 1001)])
        #expect(tick(&kilos, 1, 11) == .refused("Weight must be 0 to 1,000 kg"))
    }

    /// What the "Log set" intent does: the log is read from disk and nothing else is known.
    @Test func logsASetFromTheStoredLogAlone() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("adaptiv-intent-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try SessionLogStore(directory: directory)
            .write(log([logBlock(1, [row(11), row(12)], exercise: 1001)]), now: now)

        let store = SessionLogStore(directory: directory)
        let outcome = try store.update(u(1), now: now) {
            SetLogger.logSet(&$0, blockId: u(1), rowKey: u(11), now: now)
        }
        guard case .logged(let logged) = outcome else {
            Issue.record("Not logged")
            return
        }
        #expect(logged.rest?.total == 150 && logged.rest?.name == "Bench Press")
        #expect(logged.nextLabel == "Bench Press · Set 2 of 2")
    }

    @Test func untickingStopsItsOwnTimerOnly() {
        var value = log([logBlock(1, [row(11), row(12)], exercise: 1001)])
        _ = tick(&value, 1, 11)
        _ = tick(&value, 1, 12)
        SetLogger.unlogSet(&value, blockId: u(1), rowKey: u(11))
        #expect(value.restTimer?.rowKey == u(12))
        #expect(value.row(u(1), u(11))?.isLogged == false)
        SetLogger.unlogSet(&value, blockId: u(1), rowKey: u(12))
        #expect(value.restTimer == nil)
    }
}
