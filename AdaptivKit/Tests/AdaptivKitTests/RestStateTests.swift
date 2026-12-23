import Foundation
import Testing

@testable import AdaptivKit

// The cases of the web app's `rest.test.ts` not covered by the set logger's tests, and what the bar, the
// notification and the Live Activity make of a log.

private let now = moment("2026-11-03T12:00:00Z")

private func restLog(superset: Bool = false, rest: Int? = 120) -> SessionLog {
    let group: Int? = superset ? 7 : nil
    var log = SessionLog(
        sessionId: u(1), savedAt: Instant(now),
        exercises: [LogExercise(id: u(100), name: "Squat"), LogExercise(id: u(101), name: "Row", defaultRestS: 75)],
        info: LogSessionInfo(
            isStrength: true, title: "Legs", startedAt: Instant(now.addingTimeInterval(-600)),
            events: [.init(event: "start", at: Instant(now.addingTimeInterval(-600)))]),
        blocks: positioned(
            logBlock(
                10, [logRow(11, reps: "5"), logRow(12, reps: "5")], superset: group, exercise: 100, rest: rest),
            logBlock(
                20, [logRow(21, reps: "8"), logRow(22, reps: "8")], superset: group, exercise: 101, rest: rest)))
    log.startedHere = true
    return log
}

private func logged(_ log: inout SessionLog, _ block: Int, _ row: Int) {
    _ = SetLogger.logSet(&log, blockId: u(block), rowKey: u(row), now: now)
}

private func running(superset: Bool = false) -> SessionLog {
    var log = restLog(superset: superset)
    logged(&log, 10, 11)
    if superset { logged(&log, 20, 21) }
    return log
}

struct RestRuleTests {
    @Test func overrideThenPlanThenLibraryThenNinety() {
        var log = restLog()
        #expect(log.restSeconds(log.blocks[0]) == 120)
        log.setRest(u(10), seconds: 45)
        #expect(log.restSeconds(log.blocks[0]) == 45)
        log.setRest(u(10), seconds: 99_999)
        #expect(log.restSeconds(log.blocks[0]) == 3600)
        log.setRest(u(10), seconds: -5)
        #expect(log.restSeconds(log.blocks[0]) == 0)
        let bare = restLog(rest: nil)
        #expect(bare.restSeconds(bare.blocks[0]) == 90)
        #expect(bare.restSeconds(bare.blocks[1]) == 75)
    }

    @Test func twoBlocksOfOneExerciseKeepTheirOwnRest() {
        var log = restLog(rest: nil)
        log.blocks[1].exerciseId = u(100)
        log.setRest(u(10), seconds: 30)
        #expect(log.restSeconds(log.blocks[0]) == 30)
        #expect(log.restSeconds(log.blocks[1]) == 90)
    }

    @Test func clocksArePadded() {
        #expect(Rest.clock(90) == "01:30")
        #expect(Rest.clock(0) == "00:00")
        #expect(Rest.clock(3600) == "1:00:00")
    }

    @Test func secondsLeftRoundUpAndNeverPassTheTotal() {
        let timer = RestTimer(endsAtMs: Rest.milliseconds(now) + 10_500, total: 10)
        #expect(Rest.secondsLeft(timer, now: now) == 10)
        #expect(Rest.secondsLeft(timer, now: now.addingTimeInterval(2)) == 9)
        #expect(Rest.secondsLeft(timer, now: now.addingTimeInterval(30)) == 0)
    }

    @Test func adjustKeepsTheNextLabelAndStopsAtNow() {
        let timer = RestTimer(
            endsAtMs: Rest.milliseconds(now) + 5_000, total: 10, name: "Squat", next: "Squat · Set 2 of 2")
        let shorter = timer.adjusted(by: -15, now: now)
        #expect(shorter.endsAtMs == Rest.milliseconds(now))
        #expect(shorter.total == 1)
        #expect(shorter.next == timer.next)
    }

    @Test func adjustSkipAndClear() {
        var log = running()
        let end = log.restTimer?.endsAt
        let applied1 = log.adjustRest(by: 15, now: now)
        #expect(applied1)
        #expect(log.restTimer?.total == 135)
        #expect(log.restTimer?.endsAt == end?.addingTimeInterval(15))
        let applied2 = log.clearEndedRest(now: now)
        #expect(!applied2)
        let applied3 = log.skipRest()
        #expect(applied3)
        #expect(log.restTimer == nil)
        // No timer: nothing is invented.
        let applied4 = log.adjustRest(by: 30, now: now)
        #expect(!applied4)
        let applied5 = log.skipRest()
        #expect(!applied5)
        let applied6 = log.clearEndedRest(now: now)
        #expect(!applied6)
        #expect(log.restTimer == nil)
    }

    @Test func aLateTapNeverRevivesARest() {
        var log = running()
        let later = now.addingTimeInterval(500)
        let before = log
        let applied7 = log.adjustRest(by: 30, now: later)
        #expect(!applied7)
        #expect(log == before)
        let applied8 = log.clearEndedRest(now: later)
        #expect(applied8)
        #expect(log.restTimer == nil)
    }

    @Test func unloggingARowStopsItsRest() {
        var log = running()
        log.toggleLogged(u(10), u(11), now: now)
        #expect(log.restTimer == nil)
    }

    @Test func removingAndReplacingExercisesStopTheirRest() {
        var removed = running()
        let applied9 = removed.removeAddedBlock(u(10))
        #expect(applied9)
        #expect(removed.restTimer == nil)

        var replaced = running()
        replaced.blocks[0].rows[0].setId = nil
        let applied10 = replaced.replaceExercise(u(10), with: LogExercise(id: u(102), name: "Press"))
        #expect(applied10)
        #expect(replaced.restTimer == nil)

        var other = running()
        let applied11 = other.removeAddedBlock(u(20))
        #expect(applied11)
        #expect(other.restTimer != nil)
    }

    @Test func labels() throws {
        let single = running()
        #expect(single.restLabel(try #require(single.restTimer)) == "Squat")
        #expect(single.restAfterRound(LoggerFocus.units(single.blocks)[0]) == nil)

        var repeated = running()
        repeated.blocks[1].exerciseId = u(100)
        logged(&repeated, 20, 21)
        #expect(repeated.restLabel(try #require(repeated.restTimer)) == "Squat · 2")

        let group = running(superset: true)
        #expect(group.restLabel(try #require(group.restTimer)) == "after round 1")
        #expect(group.restAfterRound(LoggerFocus.units(group.blocks)[0]) == "Rest after round 02:00")

        var off = group
        off.setRest(u(20), seconds: 0)
        #expect(off.restAfterRound(LoggerFocus.units(off.blocks)[0]) == nil)

        #expect(single.restLabel(RestTimer(endsAtMs: 1, total: 1, name: "Gone")) == "Gone")
        #expect(single.restLabel(RestTimer(endsAtMs: 1, total: 1, blockId: u(999))) == "Exercise")
    }

    @Test func midRoundStartsNoRest() {
        var log = restLog(superset: true)
        logged(&log, 10, 11)
        #expect(log.restTimer == nil)
        #expect(RestNotification.desired(log, now: now) == nil)
    }
}

struct RestButtonTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("adaptiv-rest-\(UUID().uuidString)", isDirectory: true)

    private func stored(_ store: SessionLogStore) -> SessionLog? {
        if case .log(let log) = try? store.read(u(1)) { log } else { nil }
    }

    @Test func quickTapsAllCountAndStaleButtonsDoNothing() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SessionLogStore(directory: directory)
        let log = running()
        try store.write(log, now: now)
        let key = try #require(log.restTimer?.key)

        #expect(try store.applyRest(.add(seconds: 30), sessionId: u(1), timerKey: key, now: now))
        #expect(try store.applyRest(.add(seconds: 30), sessionId: u(1), timerKey: key, now: now))
        #expect(stored(store)?.restTimer?.total == 180)

        // Drawn for another timer, or another session.
        #expect(try !store.applyRest(.skip, sessionId: u(1), timerKey: u(999).wire, now: now))
        #expect(try !store.applyRest(.skip, sessionId: u(2), timerKey: key, now: now))
        #expect(stored(store)?.restTimer != nil)

        #expect(try store.applyRest(.skip, sessionId: u(1), timerKey: key, now: now))
        #expect(stored(store)?.restTimer == nil)
        #expect(try !store.applyRest(.add(seconds: 30), sessionId: u(1), timerKey: key, now: now))
        #expect(stored(store)?.restTimer == nil)
    }

    @Test func theMarksSurviveTheFile() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SessionLogStore(directory: directory)
        var log = running()
        log.hasStartedActivity = true
        log.markOver()
        try store.write(log, now: now)
        #expect(stored(store)?.isOver == true)
        #expect(stored(store)?.hasStartedActivity == true)
        #expect(stored(store)?.restTimer == nil)
    }
}

struct WorkoutOutsideTests {
    @Test func theNotificationNamesTheNextSet() throws {
        let log = running()
        let desired = try #require(RestNotification.desired(log, now: now))
        #expect(desired.identifier == "rest.\(u(1).wire)")
        #expect(RestNotification.sessionId(of: desired.identifier) == u(1))
        #expect(RestNotification.sessionId(of: "other") == nil)
        #expect(desired.title == "Rest over")
        #expect(desired.body == "Next: Squat · Set 2 of 2")
        #expect(desired.endsAt == log.restTimer?.endsAt)
        #expect(desired.rowKey == u(11))
    }

    @Test func allSetsDone() throws {
        var log = restLog()
        for (block, row) in [(10, 11), (10, 12), (20, 21), (20, 22)] { logged(&log, block, row) }
        #expect(RestNotification.desired(log, now: now)?.body == "All sets done — finish when ready")
        let content = try #require(WorkoutActivityContent.desired(log, now: now))
        #expect(content.next == nil)
        #expect(content.isDone)
    }

    @Test func typingChangesNothing() {
        let log = running()
        var typed = log
        // A set that is not the one shown.
        typed.patchRow(u(20), u(22)) { $0.weight = "102.5" }
        typed.notes.notes = "Fine"
        #expect(RestNotification.desired(typed, now: now) == RestNotification.desired(log, now: now))
        #expect(WorkoutActivityContent.desired(typed, now: now) == WorkoutActivityContent.desired(log, now: now))
        let first = WorkoutActivityContent.desired(log, now: now)
        #expect(first == WorkoutActivityContent.desired(log, now: now.addingTimeInterval(3)))
    }

    @Test func whatHappensToTheNotification() throws {
        let log = running()
        let scheduled = try #require(RestNotification.desired(log, now: now))
        let later = now.addingTimeInterval(121)
        #expect(RestNotificationChange.after(previous: nil, log: log, now: now) == .schedule(scheduled))

        // It ran out: the delivered one stays, with the timer still stored or already cleared.
        #expect(RestNotificationChange.after(previous: scheduled, log: log, now: later) == .keep)
        #expect(RestNotificationChange.after(previous: nil, log: log, now: later) == .keep)
        var cleared = log
        cleared.clearEndedRest(now: later)
        #expect(RestNotificationChange.after(previous: scheduled, log: cleared, now: later) == .keep)

        var skipped = log
        skipped.skipRest()
        #expect(RestNotificationChange.after(previous: scheduled, log: skipped, now: now) == .remove)
        #expect(RestNotificationChange.after(previous: nil, log: skipped, now: now) == .remove)
        var unticked = log
        unticked.unlogRow(u(10), u(11))
        #expect(RestNotificationChange.after(previous: scheduled, log: unticked, now: later) == .remove)
        // Shortened to nothing before its time.
        var shortened = log
        shortened.adjustRest(by: -300, now: now)
        #expect(RestNotificationChange.after(previous: scheduled, log: shortened, now: now) == .remove)

        var over = log
        over.markOver()
        #expect(RestNotificationChange.after(previous: scheduled, log: over, now: later) == .remove)
        #expect(RestNotificationChange.after(previous: scheduled, log: nil, now: later) == .remove)
    }

    @Test func theActivityShowsTheRest() throws {
        let log = running()
        let content = try #require(WorkoutActivityContent.desired(log, now: now))
        #expect(content.title == "Legs")
        #expect(content.clockStart == now.addingTimeInterval(-600))
        #expect(content.pausedSeconds == nil)
        #expect(content.resting?.total == 120)
        #expect(content.resting?.label == "Squat")
        #expect(content.resting?.timerKey == u(11).wire)
        #expect(content.resting?.interval.lowerBound == now)
        #expect(content.next == "Squat · Set 2 of 2")
        #expect(!content.isDone)

        let over = try #require(WorkoutActivityContent.desired(log, now: now.addingTimeInterval(121)))
        #expect(over.resting == nil)
        #expect(over.next == "Squat · Set 2 of 2")
    }

    @Test func theActivityClockLeavesPausesOut() throws {
        var log = restLog()
        log.pause(now: now.addingTimeInterval(-100), serverStatus: .inProgress)
        let paused = try #require(WorkoutActivityContent.desired(log, now: now))
        #expect(paused.pausedSeconds == 500)
        log.resume(now: now.addingTimeInterval(-40), serverStatus: .inProgress)
        let resumed = try #require(WorkoutActivityContent.desired(log, now: now))
        #expect(resumed.pausedSeconds == nil)
        #expect(resumed.clockStart == now.addingTimeInterval(-540))
    }

    @Test func onlyARunningStrengthWorkoutHasAnActivity() {
        var log = running()
        log.markOver()
        #expect(WorkoutActivityContent.desired(log, now: now) == nil)
        #expect(RestNotification.desired(log, now: now) == nil)
        var cardio = running()
        cardio.info?.isStrength = false
        #expect(WorkoutActivityContent.desired(cardio, now: now) == nil)
        var unknown = running()
        unknown.info = nil
        #expect(WorkoutActivityContent.desired(unknown, now: now) == nil)
    }
}

/// What the observer of a store was told.
private final class Told: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [(UUID, SessionLog?)] = []

    func add(_ id: UUID, _ log: SessionLog?) {
        lock.withLock { values.append((id, log)) }
    }

    var all: [(UUID, SessionLog?)] { lock.withLock { values } }
}

struct SessionLogSignalTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("adaptiv-signal-\(UUID().uuidString)", isDirectory: true)

    private func clean() { try? FileManager.default.removeItem(at: directory) }

    @Test func tellsEveryChangeAndOnlyChanges() throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        let told = Told()
        let token = store.addObserver { told.add($0, $1) }

        _ = try store.loadOrCreate(u(1), now: now) { running() }
        _ = try store.loadOrCreate(u(1), now: now) { running() }
        #expect(told.all.count == 1)
        try store.update(u(1), now: now) { _ in }
        #expect(told.all.count == 1)
        try store.update(u(1), now: now) { _ = $0.skipRest() }
        #expect(told.all.count == 2)
        #expect(told.all.last?.1?.restTimer == nil)
        try store.write(running(), now: now)
        #expect(told.all.count == 3)
        try store.end(u(1))
        #expect(told.all.count == 4)
        #expect(told.all.last?.0 == u(1))
        #expect(told.all.last?.1 == nil)
        // Nothing for an ended session.
        try store.write(running(), now: now)
        try store.update(u(1), now: now) { _ = $0.skipRest() }
        #expect(told.all.count == 4)

        store.removeObserver(token)
        try store.end(u(2))
        #expect(told.all.count == 4)
    }

    @Test func anObserverMayReadTheStore() throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        let told = Told()
        store.addObserver { [weak store] id, _ in
            if case .log(let log)? = try? store?.read(id) { told.add(id, log) } else { told.add(id, nil) }
        }
        try store.write(running(), now: now)
        try store.update(u(1), now: now) { _ = $0.skipRest() }
        try store.end(u(1))
        #expect(told.all.count == 3)
        #expect(told.all[1].1?.restTimer == nil)
        #expect(told.all[2].1 == nil)
    }

    @Test func theStreamTellsOfItsSession() async throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        var changes = store.changes(of: u(1)).makeAsyncIterator()
        try store.end(u(2))
        try store.write(running(), now: now)
        #expect(await changes.next() != nil)
    }
}
