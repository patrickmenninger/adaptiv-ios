import Foundation
import Testing

@testable import AdaptivKit

// The set the Live Activity shows, its "Log set" button and the address it opens the app with.

private let now = moment("2026-11-03T12:00:00Z")

private func setLog(
    _ blocks: [LogBlock], unit: WeightUnit = .kg, rest: Int? = 120
) -> SessionLog {
    var log = SessionLog(
        sessionId: u(1), savedAt: Instant(now), unit: unit,
        exercises: [LogExercise(id: u(100), name: "Squat"), LogExercise(id: u(101), name: "Row")],
        info: LogSessionInfo(isStrength: true, title: "Legs", startedAt: Instant(now.addingTimeInterval(-600))),
        blocks: blocks)
    if let rest { for block in blocks { log.setRest(block.id, seconds: rest) } }
    log.startedHere = true
    return log
}

private func row(_ key: Int, _ reps: String = "5", _ weight: String = "100", _ rpe: String = "", planned: Int? = nil)
    -> LogRow
{
    logRow(key, planned: planned, reps: reps, weight: weight, rpe: rpe)
}

private func plain(rest: Int? = 120) -> SessionLog {
    setLog([logBlock(10, [row(11, "5", "100", "8"), row(12)], exercise: 100)], rest: rest)
}

private func superset() -> SessionLog {
    setLog(
        positioned(
            logBlock(10, [row(11), row(12)], superset: 7, exercise: 100),
            logBlock(20, [row(21, "8", ""), row(22, "8", "")], superset: 7, exercise: 101)))
}

private func current(_ log: SessionLog, at date: Date = now) -> WorkoutActivityContent.CurrentSet? {
    WorkoutActivityContent.desired(log, now: date)?.current
}

/// `current` and `next` must name the same set.
private func expectAgreement(_ log: SessionLog) {
    let content = WorkoutActivityContent.desired(log, now: now)
    #expect(content?.next == content?.current.map { "\($0.exercise) · \($0.place)" })
}

private func tick(_ log: inout SessionLog, _ block: Int, _ row: Int) {
    _ = SetLogger.logSet(&log, blockId: u(block), rowKey: u(row), setId: u(70), now: now)
}

struct CurrentSetTests {
    @Test func theNextSetWithWhatWouldBeLogged() throws {
        let set = try #require(current(plain()))
        #expect(
            set
                == WorkoutActivityContent.CurrentSet(
                    exercise: "Squat", number: 1, count: 2, values: "100 kg × 5 · RPE 8", canLog: true,
                    blockId: u(10), rowKey: u(11)))
        #expect(set.place == "Set 1 of 2")
        expectAgreement(plain())
    }

    @Test func valuesAreWrittenFromWhatWouldBeSaved() {
        let pounds = setLog([logBlock(10, [row(11, "5", "22,5", "8,5")], exercise: 100)], unit: .lb)
        #expect(current(pounds)?.values == "22.5 lb × 5 · RPE 8.5")
        let bodyweight = setLog([logBlock(10, [row(11, "8", "")], exercise: 100)])
        #expect(current(bodyweight)?.values == "BW × 8")
        #expect(current(bodyweight)?.canLog == true)
        // A typed 0 is a real 0.
        let zero = setLog([logBlock(10, [row(11, "8", "0")], exercise: 100)])
        #expect(current(zero)?.values == "0 kg × 8")
    }

    @Test func missingAndInvalidValuesShowTheTargetOrNothing() {
        for bad in [row(11, ""), row(11, "5.5"), row(11, "5", "abc"), row(11, "5", "100", "7.3")] {
            let log = setLog([logBlock(10, [bad], exercise: 100)])
            #expect(current(log)?.canLog == false)
            #expect(current(log)?.values == nil)
        }
        var planned = setLog([logBlock(10, [row(11, "", "100", planned: 61)], exercise: 100)])
        planned.targets = [u(61): "Target: 5 reps @ 100 kg"]
        #expect(current(planned)?.values == "Target: 5 reps @ 100 kg")
        #expect(current(planned)?.canLog == false)
        expectAgreement(planned)
    }

    @Test func theLogKeepsTheTargetsOfThePlan() throws {
        let server = ServerLogState(
            sessionId: u(1), blocks: [serverBlock(10, exercise: 100, planned: 71, position: 0)],
            plan: [planBlock(71, exercise: 100, rest: nil, sets: [(61, 5, 100, 8), (62, nil, nil, nil)])],
            unit: .kg)
        let log = SessionLog.initial(server, now: now)
        #expect(log.targets == [u(61): "Target: 5 reps @ 100 kg · RPE 8"])
        let read = try JSONDecoder().decode(SessionLog.self, from: JSONEncoder().encode(log))
        #expect(read.targets == log.targets)
    }

    @Test func aSupersetShowsTheNextMember() {
        var log = superset()
        tick(&log, 10, 11)
        #expect(current(log)?.exercise == "Row")
        #expect(current(log)?.values == "BW × 8")
        expectAgreement(log)
        tick(&log, 20, 21)
        #expect(current(log)?.rowKey == u(12))
        expectAgreement(log)
    }

    @Test func removedSetsAndExercisesAreSkipped() {
        var log = setLog(
            positioned(
                logBlock(10, [row(11, planned: 61), row(12)], exercise: 100, planned: 71),
                logBlock(20, [row(21)], exercise: 101, planned: 72)))
        log.addDeviation(LogDeviation(id: u(50), kind: .removedSet, plannedSetId: u(61)))
        #expect(current(log)?.rowKey == u(12))
        #expect(current(log)?.number == 2)
        expectAgreement(log)
        log.addDeviation(LogDeviation(id: u(51), kind: .removedExercise, plannedExerciseId: u(71)))
        #expect(current(log)?.exercise == "Row")
        expectAgreement(log)
    }

    @Test func aRepeatedExerciseIsNumbered() {
        var log = setLog(
            positioned(logBlock(10, [row(11)], exercise: 100), logBlock(20, [row(21)], exercise: 100)))
        tick(&log, 10, 11)
        #expect(current(log)?.exercise == "Squat · 2")
        expectAgreement(log)
    }

    @Test func nothingLeftHasNoSet() {
        var log = plain()
        tick(&log, 10, 11)
        tick(&log, 10, 12)
        #expect(current(log) == nil)
        #expect(WorkoutActivityContent.desired(log, now: now)?.isDone == true)
        expectAgreement(log)
    }

    @Test func theSetIsThereWhileResting() {
        var log = plain()
        tick(&log, 10, 11)
        let content = WorkoutActivityContent.desired(log, now: now)
        #expect(content?.resting != nil)
        #expect(content?.current?.rowKey == u(12))
        #expect(current(log, at: now.addingTimeInterval(500))?.rowKey == u(12))
        expectAgreement(log)
    }

    @Test func contentFromBeforeTheSetStillReads() throws {
        let old = #"{"title":"Legs","clockStart":0,"isDone":false,"next":"Squat · Set 1 of 2"}"#
        let content = try JSONDecoder().decode(WorkoutActivityContent.self, from: Data(old.utf8))
        #expect(content.current == nil)
        #expect(content.next == "Squat · Set 1 of 2")
    }
}

struct LogShownSetTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("adaptiv-activity-\(UUID().uuidString)", isDirectory: true)

    private func clean() { try? FileManager.default.removeItem(at: directory) }

    private func stored(_ store: SessionLogStore) throws -> SessionLog {
        guard case .log(let log) = try store.read(u(1)) else { throw CocoaError(.fileNoSuchFile) }
        return log
    }

    private func press(_ store: SessionLogStore, _ block: Int, _ row: Int, set: Int = 70) throws -> Bool {
        try store.logShownSet(sessionId: u(1), blockId: u(block), rowKey: u(row), setId: u(set), now: now)
    }

    @Test func givesTheLogOfTheAppsTick() throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        try store.write(plain(), now: now)
        #expect(try press(store, 10, 11))

        var ticked = plain()
        ticked.savedAt = Instant(logging: now)
        var editor = SessionLogEditor(store: SessionLogStore(directory: directory.appending(path: "app")), log: ticked)
        editor.edit(now: now) { tick(&$0, 10, 11) }
        let log = try stored(store)
        #expect(log == editor.log)
        #expect(log.restTimer?.total == 120)
        #expect(log.row(u(10), u(11))?.setId == u(70))
    }

    @Test func worksAfterTheAppWasKilled() throws {
        defer { clean() }
        try SessionLogStore(directory: directory).write(plain(rest: 0), now: now)
        #expect(try press(SessionLogStore(directory: directory), 10, 11))
        let again = SessionLogStore(directory: directory)
        #expect(try press(again, 10, 12, set: 71))
        #expect(try stored(again).blocks[0].rows.allSatisfy(\.isLogged))
    }

    private func expectNothing(_ log: SessionLog, _ block: Int, _ row: Int) throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        try store.write(log, now: now)
        let before = try stored(store)
        #expect(try !press(store, block, row))
        #expect(try stored(store) == before)
    }

    @Test func doesNothingForAnyOtherRow() throws {
        try expectNothing(plain(), 10, 12)  // Not the next one.
        try expectNothing(plain(), 10, 99)
        try expectNothing(plain(), 99, 11)
        var logged = plain()
        tick(&logged, 10, 11)
        try expectNothing(logged, 10, 11)
        var removed = setLog([logBlock(10, [row(11, planned: 61), row(12)], exercise: 100)])
        removed.addDeviation(LogDeviation(id: u(50), kind: .removedSet, plannedSetId: u(61)))
        try expectNothing(removed, 10, 11)
        try expectNothing(setLog([logBlock(10, [row(11, "")], exercise: 100)]), 10, 11)
        var over = plain()
        over.markOver()
        try expectNothing(over, 10, 11)
    }

    @Test func doesNothingWithoutALog() throws {
        defer { clean() }
        #expect(try !press(SessionLogStore(directory: directory), 10, 11))
    }

    @Test func aRunningStrengthLogIsHeld() throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        #expect(!store.holdsRunningStrengthLog(u(1)))
        var log = plain()
        try store.write(log, now: now)
        #expect(store.holdsRunningStrengthLog(u(1)))
        log.markOver()
        try store.write(log, now: now)
        #expect(!store.holdsRunningStrengthLog(u(1)))
    }
}

struct ActivityPressTests {
    @Test func logWaitsAfterAnAcceptedPress() {
        var presses = ActivityPresses()
        #expect(presses.allowsLog(u(1), now: now))
        presses.accepted(u(1), now: now)
        #expect(!presses.allowsLog(u(1), now: now))
        #expect(!presses.allowsLog(u(1), now: now.addingTimeInterval(1.4)))
        #expect(presses.allowsLog(u(1), now: now.addingTimeInterval(1.5)))
        #expect(presses.allowsLog(u(2), now: now))
        // The clock was set back.
        #expect(presses.allowsLog(u(1), now: now.addingTimeInterval(-60)))
    }
}

struct AppLinkTests {
    @Test func readsWhatItWrites() throws {
        let url = try #require(AppLink.session(u(1)).url)
        #expect(url.absoluteString == "adaptiv://session/\(u(1).wire)")
        #expect(AppLink(url) == .session(u(1)))
    }

    @Test(arguments: [
        "https://session/00000000-0000-4000-8000-000000000001",
        "adaptiv://workout/00000000-0000-4000-8000-000000000001",
        "adaptiv://session",
        "adaptiv://session/",
        "adaptiv://session/abc",
        "adaptiv://session/00000000-0000-4000-8000-000000000001/",
        "adaptiv://session/00000000-0000-4000-8000-000000000001/more",
        "adaptiv://session/00000000-0000-4000-8000-000000000001?a=1",
        "adaptiv://session/00000000-0000-4000-8000-000000000001#a",
        "adaptiv://user@session/00000000-0000-4000-8000-000000000001",
        "adaptiv://session:80/00000000-0000-4000-8000-000000000001",
    ])
    func ignoresAnythingElse(_ text: String) throws {
        #expect(AppLink(try #require(URL(string: text))) == nil)
    }
}
