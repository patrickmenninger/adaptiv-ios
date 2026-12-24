import Foundation
import Testing

@testable import AdaptivKit

// Ports of `live-steps.test.ts`, `tracker-edit.test.ts`, `step-alarm.test.ts`, `timer-end.test.ts`,
// `expandIntervals` of `intervals.test.ts` (its `sessionStats` cases are in LoggingRuleTests) and
// `cardio-results.test.ts`; then the cardio parts of the log.

private func iv(
    _ type: String = "active", key: String = "k", duration: Int? = nil, distance: Double? = nil,
    targets: [PlanTarget] = [], round: Int? = nil, rounds: Int? = nil, movement: String? = nil
) -> Interval {
    Interval(
        key: key, stepType: type, durationS: duration, distanceM: distance, notes: nil, targets: targets,
        round: round, rounds: rounds, movement: movement)
}

private let pace = PlanTarget(metric: .paceSPerKm, low: 180, high: 190)

struct LiveStepsTests {
    private func window(_ total: Int, _ index: Int) -> [Int]? {
        LiveSteps.window(total: total, index: index).map {
            [$0.earlier, $0.current, $0.more, $0.doneCount] + [-1] + $0.done + [-1] + $0.next
        }
    }

    @Test func listsDoneCurrentTheNextTwoAndTheRest() {
        #expect(
            LiveSteps.window(total: 14, index: 3)
                == StepWindow(earlier: 0, done: [0, 1, 2], current: 3, next: [4, 5], more: 8, doneCount: 3))
    }

    @Test func keepsTheLatestThreeDoneRows() {
        #expect(
            LiveSteps.window(total: 14, index: 8)
                == StepWindow(earlier: 5, done: [5, 6, 7], current: 8, next: [9, 10], more: 3, doneCount: 8))
    }

    @Test func startAndEnd() {
        #expect(window(4, 0) == [0, 0, 1, 0, -1, -1, 1, 2])
        #expect(window(4, 3) == [0, 3, 0, 3, -1, 0, 1, 2, -1])
        #expect(LiveSteps.window(total: 4, index: 2)?.next == [3])
    }

    @Test func clampsTheIndexAndIsNilWithoutSteps() {
        #expect(LiveSteps.window(total: 3, index: 9)?.current == 2)
        #expect(LiveSteps.window(total: 3, index: -1)?.current == 0)
        #expect(LiveSteps.window(total: 0, index: 0) == nil)
    }

    @Test func states() {
        #expect(LiveSteps.states(total: 4, index: 1) == [.done, .current, .todo, .todo])
        #expect(LiveSteps.states(total: 0, index: 0).isEmpty)
    }

    @Test func rep() {
        let rep = LiveSteps.rep(iv(round: 2, rounds: 6))
        #expect(rep?.round == 2 && rep?.rounds == 6)
        #expect(LiveSteps.rep(iv("warmup")) == nil)
        #expect(LiveSteps.rep(nil) == nil)
    }

    private let work = iv(distance: 800, targets: [pace], round: 2, rounds: 6)

    @Test func namesAnActiveStepByTheSportsVerb() {
        #expect(LiveSteps.title(work, sport: "run", unit: .km) == "Run 800 m")
        #expect(LiveSteps.title(iv(distance: 5000), sport: "bike", unit: .km) == "Ride 5 km")
        #expect(LiveSteps.title(iv(duration: 300), sport: "run", unit: .km) == "Run 5:00")
        #expect(LiveSteps.title(iv(), sport: nil, unit: .km) == "Active")
    }

    @Test func namesOtherStepsByTypeOrExercise() {
        #expect(LiveSteps.title(iv("recovery", duration: 90), sport: "run", unit: .km) == "Recover")
        #expect(LiveSteps.title(iv("warmup", distance: 2000), sport: "run", unit: .km) == "Warm-up")
        #expect(LiveSteps.title(iv(movement: "Burpees"), sport: "other", unit: .km) == "Burpees")
    }

    @Test func typeUnderTheNameAndRepInRows() {
        #expect(LiveSteps.kindLabel(work) == "Interval")
        #expect(LiveSteps.kindLabel(iv()) == "Active")
        #expect(LiveSteps.subline(work, unit: .km) == "Interval")
        #expect(LiveSteps.subline(iv("recovery", duration: 90), unit: .km) == "1:30")
        #expect(LiveSteps.subline(iv("recovery"), unit: .km) == "Recovery")
        #expect(LiveSteps.rowName(work, sport: "run", unit: .km) == "Run 800 m · rep 2")
        #expect(LiveSteps.rowName(iv("recovery"), sport: "run", unit: .km) == "Recover")
    }

    @Test func rowDetail() {
        #expect(LiveSteps.rowDetail(work, unit: .km, paceUnit: .km) == "3:00–3:10/km")
        let warmup = iv("warmup", distance: 2000, targets: [PlanTarget(metric: .hrZone, low: 2, high: 2)])
        #expect(LiveSteps.rowDetail(warmup, unit: .km, paceUnit: .km) == "2 km · zone 2")
        #expect(LiveSteps.rowDetail(iv("recovery", duration: 90), unit: .km, paceUnit: .km) == "1:30")
        #expect(LiveSteps.rowDetail(iv(), unit: .km, paceUnit: .km) == "")
    }

    @Test func compactTargets() {
        #expect(LiveSteps.compactTarget(pace, paceUnit: .km) == "3:00–3:10/km")
        #expect(
            LiveSteps.compactTarget(PlanTarget(metric: .hrZone, low: 2, high: 3), paceUnit: .km) == "zone 2–3")
        #expect(
            LiveSteps.compactTarget(PlanTarget(metric: .powerW, low: 200, high: 220), paceUnit: .km)
                == "Power 200–220 W")
    }
}

struct TrackerEditTests {
    private let a = iv(key: "a", duration: 60)
    private let b = iv(key: "b", duration: 60)
    private let c = iv(key: "c", duration: 60)
    private let d = iv(key: "d", duration: 60)
    private let now = moment("2026-11-03T11:00:00Z")
    private let since = Instant(logging: moment("2026-11-03T10:00:00Z"))
    private var old: StepTracker { StepTracker(index: 1, since: since, key: "b") }

    /// `isTracker`: a stored tracker may lack its key; a key that is not text is not a tracker.
    @Test func readsTrackersWithAndWithoutAKey() throws {
        func read(_ json: String) -> StepTracker? {
            try? JSONDecoder().decode(StepTracker.self, from: Data(json.utf8))
        }
        let at = #""since":"2026-11-03T10:00:00.000Z""#
        #expect(read("{\"index\":1,\(at)}") == StepTracker(index: 1, since: since))
        #expect(read("{\"index\":1,\(at),\"key\":\"a\"}")?.key == "a")
        #expect(read("{\"index\":1,\(at),\"key\":3}") == nil)
        #expect(read("null") == nil)
    }

    @Test func usesTheKeyWhenTheIndexNoLongerNamesIt() {
        #expect(StepTracker.index(StepTracker(index: 0, since: since, key: "c"), in: [a, b, c]) == 2)
        #expect(StepTracker.index(StepTracker(index: 1, since: since, key: "b"), in: [a, b, c]) == 1)
        #expect(StepTracker.index(StepTracker(index: 9, since: since), in: [a, b]) == 1)
        #expect(StepTracker.index(nil, in: [a]) == 0)
    }

    private func after(_ old: StepTracker?, _ from: [Interval], _ to: [Interval]) -> (StepTracker?, Bool) {
        let result = StepTracker.afterEdit(old, from: from, to: to, now: now)
        return (result.tracker, result.rearm)
    }

    @Test func notStarted() {
        let result = after(nil, [a, b], [b])
        #expect(result.0 == nil && !result.1)
    }

    @Test func currentKeptKeepsItsStart() {
        let result = after(old, [a, b, c], [d, a, b, c])
        #expect(result.0 == StepTracker(index: 2, since: since, key: "b") && !result.1)
    }

    @Test func aTrackerWithoutAKeyIsKeptByIndex() {
        let result = after(StepTracker(index: 1, since: since), [a, b, c], [a, b, c])
        #expect(result.0 == old && !result.1)
    }

    @Test func currentEditedRearms() {
        let longer = after(old, [a, b, c], [a, iv(key: "b", duration: 120), c])
        #expect(longer.0 == old && longer.1)
        let open = after(old, [a, b, c], [a, iv(key: "b"), c])
        #expect(open.0?.since == since && open.1)
    }

    @Test func aChangedNextStepRearms() {
        #expect(after(old, [a, b, c], [a, b, d]).1)
    }

    @Test func currentRemovedStartsTheNextNow() {
        let result = after(old, [a, b, c], [a, c])
        #expect(result.0 == StepTracker(index: 1, since: Instant(logging: now), key: "c") && result.1)
    }

    @Test func currentLastRemovedClamps() {
        let result = after(StepTracker(index: 2, since: since, key: "c"), [a, b, c], [a, b])
        #expect(result.0 == StepTracker(index: 1, since: Instant(logging: now), key: "b") && result.1)
    }

    @Test func allStepsRemoved() {
        let result = after(old, [a, b], [])
        #expect(result.0 == StepTracker(index: 0, since: Instant(logging: now)) && result.1)
    }
}

struct StepAlarmTests {
    private let since = moment("2026-11-03T10:00:00Z")

    private func alarm(_ list: [Interval], _ index: Int = 0) -> StepAlarm? {
        StepAlarm.forStep(list, index: index, since: since, distanceUnit: .km)
    }

    private func ends(_ seconds: Double) -> Date { since.addingTimeInterval(seconds) }

    @Test(arguments: ["warmup", "active", "recovery", "rest", "cooldown"])
    func armsATimedStepAtSinceAndDuration(type: String) {
        let list = [iv(type, duration: 90), iv(key: "n", duration: 60)]
        #expect(alarm(list)?.endsAt == ends(90))
    }

    @Test func noneForADistanceOnlyOrOpenStep() {
        let list = [iv(distance: 1000), iv(key: "b")]
        #expect(alarm(list) == nil && alarm(list, 1) == nil)
    }

    @Test func noneForAZeroDurationOrAMissingStep() {
        #expect(alarm([iv(duration: 0)]) == nil)
        #expect(alarm([iv(duration: 30)], 3) == nil)
        #expect(alarm([]) == nil)
    }

    @Test func labelsWithTheNextStep() {
        #expect(alarm([iv(duration: 60), iv("recovery", key: "r", duration: 90)])?.label == "Recovery · 1:30")
    }

    @Test func leavesTheMovementOut() {
        let list = [iv(duration: 60), iv(key: "m", duration: 120, movement: "Rowing")]
        #expect(alarm(list)?.label == "Active · 2:00")
    }

    @Test func distanceBeforeDurationWithoutWhatIsMissing() {
        let both = [iv(duration: 60), iv("recovery", key: "r", duration: 90, distance: 400)]
        #expect(alarm(both)?.label == "Recovery · 400 m · 1:30")
        #expect(alarm([iv(duration: 60), iv(key: "d", distance: 1000)])?.label == "Active · 1 km")
        #expect(alarm([iv(duration: 60), iv("cooldown", key: "n")])?.label == "Cool-down")
    }

    @Test func emptyLabelOnTheLastStep() {
        let list = [iv(duration: 60), iv("cooldown", key: "z", duration: 300)]
        #expect(alarm(list, 1) == StepAlarm(endsAt: ends(300), label: ""))
    }

    @Test func worksAcrossARepeat() {
        func row(_ id: String, _ type: StepType, _ position: Int, parent: String? = nil, rounds: Int? = nil, _ s: Int?)
            -> SessionStepRow
        {
            SessionStepRow(
                id: id, parentStepId: parent, position: position, stepType: .known(type), repeatCount: rounds,
                durationS: s)
        }
        let list = CardioPlan.intervals(rows: [
            row("w", .warmup, 0, 600), row("r", .repeat, 1, rounds: 2, nil),
            row("a", .active, 0, parent: "r", 120), row("c", .recovery, 1, parent: "r", 60),
        ])
        #expect(list.count == 5)
        #expect(alarm(list) == StepAlarm(endsAt: ends(600), label: "Active · 2:00"))
        #expect(alarm(list, 1) == StepAlarm(endsAt: ends(120), label: "Recovery · 1:00"))
        #expect(alarm(list, 2) == StepAlarm(endsAt: ends(60), label: "Active · 2:00"))
        #expect(alarm(list, 4) == StepAlarm(endsAt: ends(60), label: ""))
    }
}

struct TimerEndTests {
    private let end = moment("2026-11-03T10:00:00Z")

    private func signals(_ late: TimeInterval, played: Bool = false) -> Bool {
        TimerEnd.shouldSignal(endsAt: end, now: end.addingTimeInterval(late), alreadyPlayed: played)
    }

    @Test func onTime() { #expect(signals(0)) }
    @Test func slightlyLate() { #expect(signals(1.9)) }
    @Test func atTheLimit() { #expect(signals(TimerEnd.lateLimit)) }
    @Test func tooLate() { #expect(!signals(2.1)) }
    @Test func alreadyPlayed() { #expect(!signals(0, played: true)) }
    @Test func beforeTheEnd() { #expect(!signals(-0.001)) }
}

struct SessionIntervalTests {
    private func row(
        _ id: String, _ type: StepType, _ position: Int, parent: String? = nil, rounds: Int? = nil,
        duration: Int? = 60, targets: [CardioTarget] = [], exercise: UUID? = nil
    ) -> SessionStepRow {
        SessionStepRow(
            id: id, parentStepId: parent, position: position, stepType: .known(type), repeatCount: rounds,
            durationS: duration, targets: targets, exerciseId: exercise)
    }

    @Test func unrollsRepeatsInPositionOrder() {
        let out = CardioPlan.intervals(rows: [
            row("cool", .cooldown, 2), row("w", .warmup, 0), row("r", .repeat, 1, rounds: 2, duration: nil),
            row("rest", .recovery, 1, parent: "r", duration: 30),
            row(
                "go", .active, 0, parent: "r", duration: 20,
                targets: [CardioTarget(metric: .known(.hrZone), low: 4, high: 5)]),
        ])
        #expect(out.map(\.stepType) == ["warmup", "active", "recovery", "active", "recovery", "cooldown"])
        #expect(out.map(\.round) == [nil, 1, 1, 2, 2, nil])
        #expect(out.map(\.rounds) == [nil, 2, 2, 2, 2, nil])
        #expect(out[1].targets == [PlanTarget(metric: .hrZone, low: 4, high: 5)])
        #expect(Set(out.map(\.key)).count == out.count)
    }

    @Test func movementNamesWithAFallback() {
        let out = CardioPlan.intervals(
            rows: [row("a", .active, 0, exercise: u(1)), row("b", .active, 1), row("c", .active, 2, exercise: u(2))],
            names: [u(1): "Burpee"])
        #expect(out.map(\.movement) == ["Burpee", nil, "Unknown exercise"])
    }

    @Test func movementNamesInsideARepeat() {
        let out = CardioPlan.intervals(
            rows: [
                row("r", .repeat, 0, rounds: 2, duration: nil), row("a", .active, 0, parent: "r", exercise: u(1)),
                row("b", .recovery, 1, parent: "r"),
            ], names: [u(1): "Burpee"])
        #expect(out.map(\.movement) == ["Burpee", nil, "Burpee", nil])
    }

    @Test func emptyWithoutStepsOrARepeatCount() {
        #expect(CardioPlan.intervals(rows: []).isEmpty)
        #expect(CardioPlan.intervals(rows: [row("r", .repeat, 0), row("c", .active, 0, parent: "r")]).isEmpty)
    }
}

struct CardioResultsFormTests {
    private func form(_ change: (inout CardioResultsForm) -> Void) -> CardioResultsForm {
        var form = CardioResultsForm()
        change(&form)
        return form
    }

    private func parse(_ unit: LengthUnit = .km, _ change: (inout CardioResultsForm) -> Void) -> CardioResults? {
        try? form(change).results(unit: unit)
    }

    private func problem(_ unit: LengthUnit = .km, _ change: (inout CardioResultsForm) -> Void) -> String? {
        do throws(CardioResultsForm.Problem) {
            _ = try form(change).results(unit: unit)
            return nil
        } catch {
            return error.message
        }
    }

    @Test func emptyFieldsAreNilNeverZero() {
        #expect(parse { _ in } == CardioResults())
    }

    @Test func parsesTypedText() {
        let parsed = parse {
            $0.duration = "1:02:03"
            $0.distance = "10,25"
            $0.avgHr = "150"
            $0.maxHr = "175"
            $0.avgPower = "0"
            $0.avgCadence = "85"
            $0.elevationGain = "120.46"
            $0.notes = " ok "
        }
        #expect(
            parsed
                == CardioResults(
                    durationS: 3723, distanceM: 10250, avgHrBpm: 150, maxHrBpm: 175, avgPowerW: 0, avgCadence: 85,
                    elevationGainM: 120.5, notes: "ok"))
        #expect(parse { $0.duration = "45:30" }?.durationS == 2730)
    }

    /// The web app's unknown unit "yd" cannot be written here: the unit is a type.
    @Test func convertsTheDistanceToMetres() {
        #expect(parse(.km) { $0.distance = "5" }?.distanceM == 5000)
        #expect(parse(.mi) { $0.distance = "1.5" }?.distanceM == 2414)
        #expect(parse(.m) { $0.distance = "1500" }?.distanceM == 1500)
        #expect(CardioResultsForm.lengthUnit(sport: "run", distanceUnit: .km) == .km)
        #expect(CardioResultsForm.lengthUnit(sport: "swim", distanceUnit: .mi) == .m)
        #expect(parse(.mi) { _ in }?.distanceM == nil)
    }

    @Test func rejectsBadDistancesAndDurations() {
        #expect(problem { $0.distance = "0" } == "Distance must be more than 0.")
        #expect(problem { $0.distance = "-1" } == "Distance must be more than 0.")
        #expect(problem { $0.distance = "10000" } == "Distance is too large.")
        #expect(problem { $0.distance = "abc" } == "Distance must be a number.")
        #expect(problem(.mi) { $0.distance = "20000" } == "Distance is too large.")
        #expect(problem { $0.duration = "0:00" } == "Duration must be at least 1 second.")
        let format = "Enter the duration as h:mm:ss or m:ss, for example 45:30."
        #expect(problem { $0.duration = "5:75" } == format)
        #expect(problem { $0.duration = "abc" } == format)
        #expect(problem { $0.duration = "25:00:00" } == "Duration must be at most 24 hours.")
    }

    @Test func rejectsOutOfRangeValues() {
        #expect(problem { $0.avgHr = "24" } == "Average heart rate must be 25 to 250.")
        #expect(problem { $0.maxHr = "251" } == "Max heart rate must be 25 to 250.")
        #expect(problem { $0.avgHr = "150.5" } == "Average heart rate must be a whole number.")
        #expect(problem { $0.avgPower = "2501" } == "Average power must be 0 to 2500.")
        #expect(problem { $0.avgCadence = "301" } == "Average cadence must be 0 to 300.")
        #expect(problem { $0.avgCadence = "-1" } == "Average cadence must be 0 to 300.")
        #expect(problem { $0.elevationGain = "-5" } == "Elevation gain must be 0 or more.")
        #expect(problem { $0.notes = String(repeating: "x", count: 1001) } == "Notes must be at most 1000 characters.")
        #expect(
            problem {
                $0.avgHr = "160"
                $0.maxHr = "150"
            } == "Max heart rate cannot be below the average.")
        #expect(
            problem {
                $0.avgHr = "150"
                $0.maxHr = "150"
            } == nil)
        #expect(problem { $0.maxHr = "100" } == nil)
    }

    @Test func showsSavedResultsAsTyped() {
        let saved = CardioResults(durationS: 2730, distanceM: 5000, avgHrBpm: 150, elevationGainM: 12.5)
        let form = CardioResultsForm(saved, sport: "run", distanceUnit: .km)
        #expect(form.duration == "45:30" && form.distance == "5" && form.avgHr == "150")
        #expect(form.elevationGain == "12.5" && form.maxHr == "")
        #expect((try? form.results(unit: .km)) == saved)
    }

    /// `derivedPace` is `SessionText.derivedPace`.
    @Test func derivedPace() {
        func pace(_ sport: String?, _ m: Double?, _ s: Double?, _ unit: PaceUnit = .km) -> String? {
            SessionText.derivedPace(sport: sport, distanceM: m, durationS: s, paceUnit: unit).map {
                "\(Int($0.seconds)) \($0.per)"
            }
        }
        #expect(pace("run", 1609.344, 450, .mi) == "450 mi")
        #expect(pace("run", 10000, 3000) == "300 km")
        #expect(pace("swim", 1000, 1500, .mi) == "150 100 m")
        #expect(pace("row", 2000, 480) == nil)
        #expect(pace("run", nil, 3000) == nil && pace("run", 10000, nil) == nil)
        #expect(pace("bike", 10000, 3000) == nil && pace(nil, 10000, 3000) == nil)
    }
}

struct CardioLogTests {
    private let start = moment("2026-11-03T10:00:00Z")
    private let rows = [
        SessionStepRow(id: u(1).wire, position: 0, stepType: .known(.warmup), durationS: 600),
        SessionStepRow(id: u(2).wire, position: 1, stepType: .known(.active), durationS: 60),
    ]

    private func log() -> SessionLog {
        var log = SessionLog(sessionId: u(1), savedAt: Instant(logging: start))
        log.info = LogSessionInfo(isStrength: false, startedAt: Instant(logging: start))
        log.cardio = CardioLogPlan(sport: "run", rows: rows, movementNames: [u(9): "Row"])
        return log
    }

    @Test func startsGoesOnAndBack() {
        var log = log()
        #expect(!log.canMove(.previous) && log.canMove(.forward))
        let back = log.moveStep(.previous, now: start)
        #expect(!back && log.tracker == nil)
        let began = log.moveStep(.forward, now: start)
        #expect(began)
        #expect(log.tracker == StepTracker(index: 0, since: Instant(logging: start), key: u(1).wire))
        let later = start.addingTimeInterval(30)
        let went = log.moveStep(.forward, now: later)
        #expect(went)
        #expect(log.tracker == StepTracker(index: 1, since: Instant(logging: later), key: u(2).wire))
        let past = log.moveStep(.forward, now: later)
        #expect(!log.canMove(.forward) && !past)
        let returned = log.moveStep(.previous, now: later)
        #expect(returned && log.currentStepIndex == 0)
    }

    @Test func anExerciseOnAnEditedStepKeepsItsName() throws {
        var log = log()
        let before = log.draftSteps
        var after = before
        after[1].exerciseId = u(8)
        log.cardio?.sport = "other"
        try log.applyStepEdit(before: before, after: after, reason: "r", now: start, names: [u(8): "Sled Push"])
        #expect(log.intervals.map(\.movement) == [nil, "Sled Push"])
    }

    @Test func noStepsNoMove() {
        var log = SessionLog(sessionId: u(1), savedAt: Instant(logging: start))
        let moved = log.moveStep(.forward, now: start)
        #expect(!moved && log.tracker == nil)
    }

    @Test func trackerAndSwimCounterSurviveTheStore() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var written = log()
        written.moveStep(.forward, now: start)
        written.swim = SwimCounter(pool: .yd25, lengths: 3)
        written.resultsDraft = CardioResultsForm(
            CardioResults(distanceM: 100), sport: "swim", distanceUnit: .km)
        try SessionLogStore(directory: directory).write(written, now: start)
        let store = SessionLogStore(directory: directory)
        guard case .log(var read) = try store.read(u(1)) else {
            Issue.record("No log")
            return
        }
        read.savedAt = written.savedAt
        #expect(read == written)
        #expect(store.holdsCardioLog(u(1)) && !store.holdsStrengthLog(u(1)))
    }

    private func reread(_ change: (inout [String: Any]) -> Void) throws -> SessionLog {
        var written = log()
        written.tracker = StepTracker(index: 1, since: Instant(logging: start))
        written.swim = SwimCounter(lengths: 2)
        written.addDeviation(LogDeviation(id: u(5), kind: .other, reason: "n"))
        var object = try #require(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(written)) as? [String: Any])
        change(&object)
        return try JSONDecoder().decode(SessionLog.self, from: JSONSerialization.data(withJSONObject: object))
    }

    @Test func anOlderLogWithoutThemKeepsTheRest() throws {
        let read = try reread {
            for key in ["tracker", "swim", "cardio", "resultsDraft"] { $0[key] = nil }
        }
        #expect(read.tracker == nil && read.swim == nil && read.cardio == nil && !read.stepsUnreadable)
        #expect(read.deviations.map(\.id) == [u(5)])
    }

    @Test func unreadableOnesKeepTheRest() throws {
        let read = try reread {
            $0["tracker"] = "x"
            $0["swim"] = ["pool": "33m", "lengths": 1]
        }
        #expect(read.tracker == nil && read.swim == nil && read.cardio != nil)
        #expect(read.deviations.map(\.id) == [u(5)])
    }

    @Test func unreadableStepsAreNeverDroppedSilently() throws {
        var read = try reread { $0["steps"] = [["broken": true]] }
        #expect(read.steps == nil && read.stepsUnreadable)
        #expect(throws: SessionFinish.Refusal.self) { try SessionFinish.body(read, outcome: .completed) }
        // It stays said after the log was written again.
        let again = try JSONDecoder().decode(SessionLog.self, from: JSONEncoder().encode(read))
        #expect(again.stepsUnreadable)
        // Saving in the editor accepts the plan's steps.
        let draft = read.draftSteps
        try read.applyStepEdit(before: draft, after: draft, reason: nil, now: start)
        #expect(!read.stepsUnreadable)
        #expect(try read.finishSteps() == nil)
    }

    @Test func editedStepsKeepTheUnitsTheyWereTypedIn() throws {
        var log = SessionLog.initial(
            ServerLogState(try decodeFixture(LiveCardio.self, "session-live-cardio").view), now: start)
        let draft = log.draftSteps
        try log.applyStepEdit(before: draft, after: Array(draft.dropLast()), reason: "r", now: start)
        let miles = try edited("session-live-cardio") { view in
            edit(&view, "units") {
                $0["distance"] = "mi"
                $0["pace"] = "mi"
            }
        }
        log.refresh(from: try decoded(LiveCardio.self, from: miles).view)
        #expect(log.cardio?.distanceUnit == .km && log.cardio?.paceUnit == .km)
        #expect(log.editedRows?.count == 4)
    }
}

/// The live cardio view of a fixture.
private struct LiveCardio: Decodable {
    let view: LiveCardioView

    init(from decoder: any Decoder) throws {
        guard case .live(.cardio(let view)) = try SessionViewData(from: decoder) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a live cardio view"))
        }
        self.view = view
    }
}

struct StepClockTests {
    private let since = moment("2026-11-03T10:00:00Z")

    private func clock(_ duration: Int?, _ seconds: Double?) -> [String] {
        let shown = StepClock(
            durationS: duration, since: seconds == nil ? nil : since,
            now: since.addingTimeInterval(seconds ?? 0))
        return [shown.text, shown.caption, shown.row]
    }

    @Test func notStartedLeftOverAndOpen() {
        #expect(clock(90, nil) == ["—", "Tap Start step", "Not started"])
        #expect(clock(90, 30.9) == ["1:00", "Left", "1:00 left"])
        #expect(clock(90, 90) == ["0:00", "Left", "0:00 left"])
        #expect(clock(90, 95) == ["+0:05", "Over", "+0:05 over"])
        #expect(clock(nil, 65) == ["1:05", "In step", "1:05 in step"])
    }

    @Test func plannedFigure() {
        var log = SessionLog(sessionId: u(1), savedAt: Instant(logging: since))
        func planned(_ sport: String, _ durations: [Int?], distance: Double? = nil, total: Int? = nil) -> String {
            let rows = durations.enumerated().map {
                SessionStepRow(
                    id: u($0.offset + 1).wire, position: $0.offset, stepType: .known(.active), durationS: $0.element,
                    distanceM: distance)
            }
            log.cardio = CardioLogPlan(sport: sport, rows: rows, plannedDurationS: total)
            return log.plannedText
        }
        #expect(planned("run", [60, 120]) == "3:00")
        #expect(planned("swim", [60, nil], distance: 100) == "200 m")
        #expect(planned("run", [nil]) == "—")
        #expect(planned("other", [nil], total: 1800) == "30:00")
    }
}

struct CardioFinishTests {
    private let start = moment("2026-12-22T18:00:00Z")

    private func fixtureLog() throws -> SessionLog {
        guard case .live(.cardio(let view)) = try decodeFixture(SessionViewData.self, "session-live-cardio") else {
            throw CocoaError(.coderInvalidValue)
        }
        return SessionLog.initial(ServerLogState(view), now: start)
    }

    private func finished(_ log: SessionLog, _ change: (inout [String: Any]) -> Void = { _ in }) throws
        -> FinishedCardioView
    {
        let data = try edited("session-cardio") { view in
            view["deviations"] = [[String: Any]]()
            if let rows = log.editedRows {
                let steps = rows.map { row -> [String: Any] in
                    var step =
                        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(row.finishStep))
                            as? [String: Any]) ?? [:]
                    step["position"] = row.position
                    return step
                }
                view["doneSteps"] = ["steps": steps, "edited": true]
            }
            edit(&view, "session") {
                for key in ["perceived_effort_rpe", "feeling", "fatigue", "pain_level", "notes"] { $0[key] = NSNull() }
            }
            change(&view)
        }
        guard case .finishedCardio(let view) = try decoded(SessionViewData.self, from: data) else {
            throw CocoaError(.coderInvalidValue)
        }
        return view
    }

    @Test func editedStepsMustBeInTheFinishedSession() throws {
        var log = try fixtureLog()
        let draft = log.draftSteps
        try log.applyStepEdit(before: draft, after: Array(draft.dropLast()), reason: "r", now: start)
        let stored = try finished(log) { view in
            view["deviations"] = log.deviations.map { ["id": $0.id.wire, "kind": $0.kind.rawValue, "details": [:]] }
        }
        #expect(LeftoverLog.isSaved(log, in: stored))
        let without = try finished(log)
        #expect(!LeftoverLog.isSaved(log, in: without))
        let asPlanned = try finished(log) { view in
            view["deviations"] = log.deviations.map { ["id": $0.id.wire, "kind": $0.kind.rawValue, "details": [:]] }
            view["doneSteps"] = ["steps": [[String: Any]](), "edited": false]
        }
        #expect(!LeftoverLog.isSaved(log, in: asPlanned))
    }

    @Test func notesAndPausesMustBeInIt() throws {
        var log = try fixtureLog()
        log.notes = SessionNotesInput()
        let plain = try finished(log)
        #expect(LeftoverLog.isSaved(log, in: plain))
        var noted = log
        noted.notes.feeling = 3
        #expect(!LeftoverLog.isSaved(noted, in: plain))
        #expect(LeftoverLog.message(noted).contains("Changes, notes or pauses"))
        var paused = log
        paused.events = [LogEvent(event: .resume, at: Instant(logging: start.addingTimeInterval(1200)))]
        let ended = try finished(log) { view in
            edit(&view, "session") {
                $0["ended_at"] = "2026-12-22T18:30:00Z"
                $0["active_duration_s"] = 1320
            }
        }
        // Server events: 12 minutes, then paused. The resume on this phone adds 10 minutes.
        #expect(LeftoverLog.isSaved(paused, in: ended))
        let missed = try finished(log) { view in
            edit(&view, "session") {
                $0["ended_at"] = "2026-12-22T18:30:00Z"
                $0["active_duration_s"] = 720
            }
        }
        #expect(!LeftoverLog.isSaved(paused, in: missed))
    }

    @Test func sendsEditedStepsOnly() throws {
        var log = try fixtureLog()
        #expect(try SessionFinish.body(log, outcome: .completed).log.steps == nil)
        let draft = log.draftSteps
        try log.applyStepEdit(before: draft, after: Array(draft.dropLast()), reason: "r", now: start)
        #expect(try SessionFinish.body(log, outcome: .completed).log.steps?.count == 4)
    }
}
