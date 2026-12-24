import Foundation
import Testing

@testable import AdaptivKit

// The cardio step the Live Activity shows, its "Next" button and the alarm at the end of a timed step.

private let now = moment("2026-11-03T12:00:00Z")

private func later(_ seconds: Double) -> Date { now.addingTimeInterval(seconds) }

/// A warm-up of 10:00, two rounds of 800 m in zone 3–4 and 2:00 of recovery, and a cool-down without a time.
private let rows = [
    SessionStepRow(id: u(1).wire, position: 0, stepType: .known(.warmup), durationS: 600),
    SessionStepRow(id: u(2).wire, position: 1, stepType: .known(.repeat), repeatCount: 2),
    SessionStepRow(
        id: u(3).wire, parentStepId: u(2).wire, position: 0, stepType: .known(.active), distanceM: 800,
        targets: [CardioTarget(metric: .known(.hrZone), low: 3, high: 4)]),
    SessionStepRow(
        id: u(4).wire, parentStepId: u(2).wire, position: 1, stepType: .known(.recovery), durationS: 120),
    SessionStepRow(id: u(5).wire, position: 2, stepType: .known(.cooldown)),
]

private func cardioLog(_ steps: [SessionStepRow] = rows, sport: String = "run") -> SessionLog {
    var log = SessionLog(
        sessionId: u(1), savedAt: Instant(logging: now),
        info: LogSessionInfo(
            isStrength: false, title: "Easy Run", startedAt: Instant(logging: later(-600)),
            events: [.init(event: "start", at: Instant(logging: later(-600)))]))
    log.cardio = CardioLogPlan(sport: sport, rows: steps)
    log.startedHere = true
    return log
}

/// At the step of this place (from 0), started at `date`.
private func at(_ index: Int, since date: Date = now, _ log: SessionLog = cardioLog()) -> SessionLog {
    var log = log
    let intervals = log.intervals
    log.tracker = StepTracker(index: index, since: Instant(logging: date), key: intervals[index].key)
    return log
}

private func content(_ log: SessionLog, at date: Date = now) -> WorkoutActivityContent? {
    WorkoutActivityContent.desired(log, now: date)
}

private func step(_ log: SessionLog, at date: Date = now) -> WorkoutActivityContent.Step? {
    content(log, at: date)?.step
}

private func alarm(_ log: SessionLog, at date: Date = now) -> WorkoutNotification? {
    WorkoutNotification.desired(log, now: date)
}

private func change(
    _ previous: WorkoutNotification?, _ log: SessionLog?, at date: Date = now
) -> WorkoutNotificationChange {
    WorkoutNotificationChange.after(previous: previous, log: log, now: date)
}

struct CardioActivityContentTests {
    @Test func aTimedStep() throws {
        let log = at(0)
        let shown = try #require(content(log))
        #expect(shown.title == "Easy Run" && shown.sport == "run")
        #expect(shown.clockStart == later(-600) && shown.pausedSeconds == nil)
        #expect(shown.resting == nil && shown.current == nil && shown.next == nil && !shown.isDone)
        #expect(
            shown.step
                == WorkoutActivityContent.Step(
                    name: "Warm-up", place: "Step 1 / 6", since: now, endsAt: later(600),
                    key: try #require(log.currentStepKey), canMove: true, next: "Active · 800 m"))
    }

    @Test func aDistanceStepOfARepeatCountsUpAndNamesItsTarget() {
        let shown = step(at(1))
        #expect(shown?.name == "Run 800 m")
        #expect(shown?.place == "Step 2 / 6 · round 1/2")
        #expect(shown?.target == "zone 3–4")
        #expect(shown?.since == now && shown?.endsAt == nil)
        #expect(shown?.next == "Recovery · 2:00")
        #expect(shown?.isOver == false)
        #expect(step(at(3))?.place == "Step 4 / 6 · round 2/2")
    }

    @Test func aStepThatWasNotStartedHasNoTimes() {
        let shown = step(cardioLog())
        #expect(shown?.isStarted == false)
        #expect(shown?.since == nil && shown?.endsAt == nil && shown?.isOver == false)
        #expect(shown?.canMove == true && shown?.name == "Warm-up")
    }

    @Test func theLastStepHasNoNext() {
        let shown = step(at(5))
        #expect(shown?.canMove == false && shown?.next == nil && shown?.name == "Cool-down")
        // A single step that was not started can still be started.
        #expect(step(cardioLog([rows[0]]))?.canMove == true)
    }

    @Test func theTimeBeingUpIsMarked() {
        let log = at(0)
        #expect(step(log, at: later(599))?.isOver == false)
        #expect(step(log, at: later(600))?.isOver == true)
        #expect(step(log, at: later(600))?.endsAt == later(600))
    }

    @Test func aPauseStopsTheWorkoutsClockAndNotTheSteps() {
        var log = at(0)
        log.pause(now: now, serverStatus: .inProgress)
        #expect(content(log)?.pausedSeconds == 600)
        #expect(step(log) == step(at(0)))
    }

    @Test func editedStepsAreShown() throws {
        var log = at(0)
        let before = log.draftSteps
        var after = before
        after[0].duration = "5:00"
        try log.applyStepEdit(before: before, after: after, reason: "short", now: later(10))
        #expect(step(log)?.endsAt == later(300))
    }

    @Test func aSwimAndAWorkoutWithoutStepsShowTheTitleAndTheTime() {
        for log in [cardioLog(sport: "swim"), at(0, cardioLog(sport: "swim")), cardioLog([])] {
            #expect(content(log)?.step == nil)
            #expect(content(log)?.title == "Easy Run")
            #expect(content(log)?.clockStart == later(-600))
            #expect(alarm(log) == nil)
        }
        #expect(content(cardioLog(sport: "swim"))?.sport == "swim")
    }

    @Test func aFinishedLogHasNoActivity() {
        var log = at(0)
        log.markOver()
        #expect(content(log) == nil)
        #expect(alarm(log) == nil)
    }

    @Test func contentFromBeforeTheStepStillReads() throws {
        let old = #"{"title":"Legs","clockStart":0,"isDone":false}"#
        let read = try JSONDecoder().decode(WorkoutActivityContent.self, from: Data(old.utf8))
        #expect(read.step == nil && read.sport == nil && read.title == "Legs")
        let new = try #require(content(at(1)))
        #expect(try JSONDecoder().decode(WorkoutActivityContent.self, from: JSONEncoder().encode(new)) == new)
    }

    @Test func theNextLabelIsAlsoThereAfterAnUntimedStep() {
        let intervals = cardioLog().intervals
        #expect(StepAlarm.nextLabel(intervals, index: 1, distanceUnit: .km, sport: "run") == "Recovery · 2:00")
        #expect(StepAlarm.nextLabel(intervals, index: 5, distanceUnit: .km, sport: "run") == nil)
    }
}

struct StepNotificationTests {
    @Test func aStartedTimedStepHasOne() throws {
        let log = at(0)
        let desired = try #require(alarm(log))
        #expect(desired.identifier == "rest.\(u(1).wire)")
        #expect(desired.title == "Step done")
        #expect(desired.body == "Next: Active · 800 m")
        #expect(desired.endsAt == later(600))
        #expect(desired.stepKey == log.currentStepKey && desired.rowKey == nil)
        #expect(change(nil, log) == .schedule(desired))
    }

    @Test func theLastStepSaysToFinish() {
        #expect(alarm(at(0, cardioLog([rows[0]])))?.body == "Last step — finish when ready")
    }

    @Test func notStartedAndUntimedStepsHaveNone() {
        #expect(alarm(cardioLog()) == nil)
        #expect(change(nil, cardioLog()) == .remove)
        #expect(alarm(at(1)) == nil)
        #expect(change(nil, at(1)) == .remove)
    }

    @Test func nextAndBackRescheduleFromTheLog() throws {
        let third = at(2)
        let scheduled = try #require(alarm(third))
        // Next to an untimed step, and back to a timed one that starts again.
        var log = third
        let went = log.moveStep(.forward, now: later(5))
        #expect(went && change(scheduled, log, at: later(5)) == .remove)
        let returned = log.moveStep(.previous, now: later(9))
        #expect(returned)
        let again = try #require(alarm(log, at: later(9)))
        #expect(again.endsAt == later(129) && again.stepKey != scheduled.stepKey)
        #expect(change(scheduled, log, at: later(9)) == .schedule(again))
    }

    @Test func aPauseKeepsIt() throws {
        var log = at(0)
        let scheduled = try #require(alarm(log))
        log.pause(now: later(30), serverStatus: .inProgress)
        #expect(alarm(log, at: later(30)) == scheduled)
    }

    @Test func aStepEditMovesOrRemovesIt() throws {
        let scheduled = try #require(alarm(at(0)))
        func edited(_ duration: String) throws -> SessionLog {
            var log = at(0)
            let before = log.draftSteps
            var after = before
            after[0].duration = duration
            after[0].distance = "1"
            try log.applyStepEdit(before: before, after: after, reason: "r", now: later(60))
            return log
        }
        #expect(alarm(try edited("20:00"), at: later(60))?.endsAt == later(1200))
        // Its time taken away: timed to untimed.
        #expect(change(scheduled, try edited(""), at: later(60)) == .remove)
        // Shortened to before now: what was pending at the old time goes.
        #expect(change(scheduled, try edited("0:30"), at: later(60)) == .remove)
    }

    @Test func theDeliveredOneStaysWhileItsStepIsCurrent() throws {
        let log = at(0)
        let scheduled = try #require(alarm(log))
        let after = later(601)
        #expect(change(scheduled, log, at: after) == .keep)
        // After a relaunch nothing is known about what was scheduled.
        #expect(change(nil, log, at: after) == .keep)

        var moved = log
        let went = moved.moveStep(.forward, now: after)
        #expect(went)
        #expect(change(scheduled, moved, at: after) == .remove)
        #expect(change(nil, moved, at: after) == .remove)
    }

    @Test func anotherTimedStepThatIsOverDoesNotKeepTheDeliveredOne() throws {
        let first = try #require(alarm(at(0)))
        let third = at(2, since: later(700))
        #expect(change(first, third, at: later(900)) == .remove)
    }

    @Test func finishingAndDiscardingRemoveIt() throws {
        let scheduled = try #require(alarm(at(0)))
        var over = at(0)
        over.markOver()
        #expect(change(scheduled, over) == .remove)
        #expect(change(scheduled, nil) == .remove)
        #expect(change(nil, over, at: later(601)) == .remove)
    }
}

struct MoveShownStepTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("adaptiv-step-\(UUID().uuidString)", isDirectory: true)

    private func clean() { try? FileManager.default.removeItem(at: directory) }

    private func stored(_ store: SessionLogStore) throws -> SessionLog {
        guard case .log(let log) = try store.read(u(1)) else { throw CocoaError(.fileNoSuchFile) }
        return log
    }

    private func press(_ store: SessionLogStore, _ key: String?, at date: Date = now) throws -> Bool {
        try store.moveShownStep(sessionId: u(1), stepKey: key ?? "", now: date)
    }

    @Test func givesTheLogOfTheAppsButton() throws {
        defer { clean() }
        for start in [cardioLog(), at(0), at(2)] {
            let store = SessionLogStore(directory: directory.appending(path: "activity"))
            try store.write(start, now: now)
            #expect(try press(store, start.currentStepKey, at: later(3)))

            let app = SessionLogStore(directory: directory.appending(path: "app"))
            try app.write(start, now: now)
            var editor = SessionLogEditor(store: app, log: try stored(app))
            editor.edit(now: later(3)) { _ = $0.moveStep(.forward, now: later(3)) }
            var log = try stored(store)
            log.savedAt = editor.log.savedAt
            #expect(log == editor.log)
            clean()
        }
    }

    @Test func startsAndGoesOnAfterAKill() throws {
        defer { clean() }
        try SessionLogStore(directory: directory).write(cardioLog(), now: now)
        let first = SessionLogStore(directory: directory)
        #expect(try press(first, try stored(first).currentStepKey))
        #expect(try stored(first).tracker == StepTracker(index: 0, since: Instant(logging: now), key: u(1).wire))
        let second = SessionLogStore(directory: directory)
        #expect(try press(second, try stored(second).currentStepKey, at: later(7)))
        #expect(try stored(second).currentStepIndex == 1)
    }

    private func expectNothing(_ log: SessionLog, _ key: String?) throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        try store.write(log, now: now)
        let before = try stored(store)
        #expect(try !press(store, key, at: later(2)))
        #expect(try stored(store) == before)
    }

    @Test func doesNothingForAnotherStep() throws {
        try expectNothing(at(1), at(0).currentStepKey)
        // The same step, started again since the button was drawn.
        try expectNothing(at(1, since: later(1)), at(1).currentStepKey)
        // "Start step" after the step was started.
        try expectNothing(at(0), cardioLog().currentStepKey)
        try expectNothing(at(5), at(5).currentStepKey)
        var over = at(0)
        over.markOver()
        try expectNothing(over, at(0).currentStepKey)
        try expectNothing(cardioLog([]), "")
    }

    @Test func doesNothingWithoutALog() throws {
        defer { clean() }
        #expect(try !press(SessionLogStore(directory: directory), at(0).currentStepKey))
    }

    @Test func aRunningCardioLogIsHeld() throws {
        defer { clean() }
        let store = SessionLogStore(directory: directory)
        try store.write(cardioLog(), now: now)
        #expect(store.holdsRunningLog(u(1)))
    }
}

/// The step editor was open in the app while "Next" was pressed on the Lock Screen.
struct EditAfterAMoveTests {
    private func edited(
        opened: Int, moved: Int, _ change: (inout [DraftStep]) -> Void
    ) throws -> (log: SessionLog, before: [DraftStep]) {
        var log = at(opened)
        let before = log.draftSteps
        var after = before
        change(&after)
        log.tracker = at(moved, since: later(30)).tracker
        try log.applyStepEdit(before: before, after: after, reason: "r", now: later(40))
        return (log, before)
    }

    @Test func aChangeOfAStepFinishedMeanwhileIsLeftOut() throws {
        let result = try edited(opened: 0, moved: 1) { $0[0].duration = "1:00" }
        #expect(result.log.steps == nil && result.log.deviations.isEmpty)
        #expect(result.log.tracker == at(1, since: later(30)).tracker)
    }

    @Test func aFinishedStepRemovedMeanwhileStays() throws {
        let result = try edited(opened: 0, moved: 1) {
            $0.removeFirst()
            $0[1].duration = "3:00"
            $0[1].distance = "1"
        }
        #expect(result.log.steps?.first == result.before.first)
        #expect(result.log.steps?.count == 3)
        #expect(result.log.intervals.last?.durationS == 180)
        #expect(result.log.tracker == at(1, since: later(30)).tracker)
    }

    @Test func theDoneStepsOfTheRepeatBeingDoneStay() {
        let before = cardioLog().draftSteps
        let locked = SessionSteps.lockedKeys(before, intervals: cardioLog().intervals, currentIndex: 4)
        var after = before
        after[1].children.removeFirst()
        after.remove(at: 0)
        #expect(SessionSteps.keepingDone(after, before: before, locked: locked) == before)
    }

    @Test func withNothingNewlyDoneTheEditIsAsMade() {
        let before = cardioLog().draftSteps
        var after = before
        after[2].duration = "4:00"
        after.append(DraftStep.blank(.active))
        for index in [0, 2] {
            let locked = SessionSteps.lockedKeys(before, intervals: cardioLog().intervals, currentIndex: index)
            #expect(SessionSteps.keepingDone(after, before: before, locked: locked) == after)
        }
    }
}
