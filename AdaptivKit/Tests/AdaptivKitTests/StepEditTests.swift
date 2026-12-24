import Foundation
import Testing

@testable import AdaptivKit

// Ports of `domain/sessions/step-edits.test.ts`. `describeStepChange` cases use the changes a round
// records, as the log holds them.

private let km = Units(weight: .kg, distance: .km, pace: .km)
private let mi = Units(weight: .kg, distance: .mi, pace: .mi)

private let paceTarget = CardioTarget(metric: .known(.paceSPerKm), low: 240, high: 255)
private let zoneTarget = CardioTarget(metric: .known(.hrZone), low: 4, high: 5)

private let planRows = [
    SessionStepRow(id: u(1).wire, position: 0, stepType: .known(.warmup), durationS: 600, notes: "easy"),
    SessionStepRow(id: u(2).wire, position: 1, stepType: .known(.repeat), repeatCount: 3),
    SessionStepRow(
        id: u(3).wire, parentStepId: u(2).wire, position: 0, stepType: .known(.active), durationS: 300,
        distanceM: 1200, targets: [paceTarget, zoneTarget]),
    SessionStepRow(id: u(4).wire, parentStepId: u(2).wire, position: 1, stepType: .known(.recovery), durationS: 90),
    SessionStepRow(id: u(5).wire, position: 2, stepType: .known(.cooldown), durationS: 300),
]

private let planned = Set(planRows.map(\.id))

private func plan(_ units: Units = km, sport: String = "run") -> [DraftStep] {
    SessionSteps.fromPlan(planRows, sport: sport, units: units)
}

private func rowsOf(_ steps: [DraftStep], _ units: Units = km, sport: String = "run") throws -> [SessionStepRow] {
    try SessionSteps.rows(steps, sport: sport, units: units)
}

/// An added step; `n` stands for the web tests' key.
private func mk(
    _ n: Int = 100, type: StepType = .active, rounds: String = "", duration: String = "2:00", distance: String = "",
    exercise: UUID? = nil, targets: [DraftTarget] = [], children: [DraftStep] = []
) -> DraftStep {
    DraftStep(
        key: u(n), stepType: .known(type), repeatCount: rounds, duration: duration, distance: distance,
        exerciseId: exercise, targets: targets, children: children)
}

private func edit(_ steps: [DraftStep], _ i: Int, _ change: (inout DraftStep) -> Void) -> [DraftStep] {
    var steps = steps
    change(&steps[i])
    return steps
}

private func editChild(_ steps: [DraftStep], _ i: Int, _ j: Int, _ change: (inout DraftStep) -> Void) -> [DraftStep] {
    var steps = steps
    change(&steps[i].children[j])
    return steps
}

private func devs(
    _ before: [DraftStep], _ after: [DraftStep], reason: String? = "r", units: Units = km, sport: String = "run"
) -> [LogDeviation] {
    SessionSteps.deviations(
        before: before, after: after, reason: reason, sport: sport, units: units, planned: planned)
}

private func field(_ change: LogDeviation?, _ name: String, _ end: String) -> JSONValue? {
    guard case .object(let fields)? = change?.details["fields"], case .object(let pair)? = fields[name] else {
        return nil
    }
    return pair[end]
}

private func kinds(_ changes: [LogDeviation]) -> [String] {
    changes.compactMap { $0.details["change"]?.stringValue }
}

private func ivs(_ steps: [DraftStep]) throws -> [Interval] {
    CardioPlan.intervals(rows: try rowsOf(steps))
}

private func target(_ metric: TargetMetric, _ low: Double, _ high: Double) -> JSONValue {
    .object([
        "metric": .string(metric.rawValue), "low": SessionSteps.json(low), "high": SessionSteps.json(high),
    ])
}

private func emptyLog() -> SessionLog {
    SessionLog(sessionId: u(1), savedAt: Instant(logging: moment("2026-11-03T10:00:00Z")))
}

private func cardioLog(_ rows: [SessionStepRow] = planRows, sport: String = "run") -> SessionLog {
    var log = emptyLog()
    log.cardio = CardioLogPlan(sport: sport, rows: rows)
    return log
}

struct StepRowsTests {
    @Test func roundTripsIdsParentsPositionsValuesAndTargets() throws {
        #expect(try rowsOf(plan()).sorted { $0.id < $1.id } == planRows)
    }

    @Test func anUntouchedPlanInMilesComesBackExactly() throws {
        let state = plan(mi)
        #expect(try rowsOf(state, mi).sorted { $0.id < $1.id } == planRows)

        let edited = try rowsOf(editChild(state, 1, 0) { $0.distance = "1" }, mi)
        let step = try #require(edited.first { $0.id == u(3).wire })
        #expect(step.distanceM == 1609.3 && step.durationS == 300 && step.targets == [paceTarget, zoneTarget])

        let swapped = try rowsOf(
            editChild(state, 1, 0) {
                $0.targets = [$0.targets[0], DraftTarget(metric: .known(.hrZone), low: "2", high: "3")]
            }, mi)
        let changed = try #require(swapped.first { $0.id == u(3).wire })
        #expect(changed.targets == [paceTarget, CardioTarget(metric: .known(.hrZone), low: 2, high: 3)])
        #expect(changed.distanceM == 1200)
    }

    @Test func changesInMilesUseTheExactPlanValuesAsFrom() {
        let state = plan(mi)
        let changes = devs(state, editChild(state, 1, 0) { $0.distance = "1" }, units: mi)
        #expect(field(changes.first, "distance_m", "from") == .number(1200))
        #expect(field(changes.first, "distance_m", "to") == .number(1609.3))
        #expect(
            changes.first?.details["step"]
                == .object(["step_type": .string("active"), "distance_m": .number(1200), "duration_s": .number(300)]))
        #expect(devs(state, state, reason: nil, units: mi).isEmpty)
        #expect(!SessionSteps.needsReason(before: state, after: state, planned: planned))
    }

    @Test func roundTripsInMiles() throws {
        let row = try #require(try rowsOf(plan(mi), mi).first { $0.id == u(3).wire })
        #expect(row.distanceM == 1200)
        #expect(row.targets == [paceTarget, zoneTarget])
    }

    @Test func plannedStepsKeepThePlannedIdAsKey() {
        let steps = plan()
        #expect(steps[1].rowId == u(2) && steps[1].key == u(2))
        #expect(steps[1].children.map(\.rowId) == [u(3), u(4)])
    }

    @Test func addedStepsUseTheirKeyAsRowId() throws {
        let rows = try rowsOf([mk(101, type: .repeat, rounds: "2", duration: "", children: [mk(102)])])
        #expect(rows.map(\.id) == [u(101).wire, u(102).wire])
        #expect(rows.map(\.parentStepId) == [nil, u(101).wire])
        #expect(rows[0].repeatCount == 2 && rows[1].durationS == 120 && rows[1].position == 0)
        #expect(CardioPlan.intervals(rows: rows).map(\.key) == ["\(u(102).wire):1", "\(u(102).wire):2"])
    }

    @Test func expandsLikeThePlanRows() throws {
        let edited = try ivs(plan())
        let stored = CardioPlan.intervals(rows: planRows)
        #expect(edited.map(\.key) == stored.map(\.key))
        #expect(edited.map(\.durationS) == stored.map(\.durationS))
    }

    private func problems(_ steps: [DraftStep], sport: String = "run") -> [String] {
        do throws(StepProblems) {
            _ = try SessionSteps.rows(steps, sport: sport, units: km)
            return []
        } catch {
            return error.lines
        }
    }

    @Test func reportsAnEmptyRepeatAsAReadableError() {
        #expect(
            problems([mk(), mk(103, type: .repeat, rounds: "4", duration: "")])
                == ["Step 2: A repeat needs at least one step"])
    }

    @Test func reportsInvalidStateAsErrors() throws {
        #expect(!problems([mk(distance: "abc")]).isEmpty)
        let empty = problems([mk(type: .repeat, duration: "")])
        #expect(empty.first?.hasPrefix("Step 1") == true)
        #expect(empty.contains { $0.contains("repeat count") })
        // Exercises are dropped for a run, as in the planner.
        #expect(try rowsOf([mk(exercise: u(77))])[0].exerciseId == nil)
        #expect(try rowsOf([mk(exercise: u(77))], sport: "other")[0].exerciseId == u(77))
    }

    @Test func numbersAStepOfARepeatWithADot() {
        let steps = [mk(type: .repeat, rounds: "2", duration: "", children: [mk(104, distance: "abc")])]
        #expect(problems(steps).first?.hasPrefix("Step 1.1: ") == true)
    }
}

struct StepRoundDeviationTests {
    @Test func aRemovedPlannedStep() {
        let changes = devs(plan(), Array(plan().prefix(2)))
        #expect(changes.count == 1)
        let change = changes[0]
        #expect(change.kind == .other && change.plannedCardioStepId == u(5) && change.reason == "r")
        #expect(change.plannedExerciseId == nil && change.plannedSetId == nil)
        #expect(kinds(changes) == ["removed_step"])
        #expect(
            change.details["step"]
                == .object(["step_type": .string("cooldown"), "duration_s": .number(300), "distance_m": .null]))
    }

    @Test func aRemovedRepeatReportsOnlyTheRepeat() {
        let before = plan()
        #expect(devs(before, [before[0], before[2]]).map(\.plannedCardioStepId) == [u(2)])
    }

    @Test func aRemovedRepeatChild() {
        let before = plan()
        let changes = devs(before, edit(before, 1) { $0.children.removeFirst() })
        #expect(changes.map(\.plannedCardioStepId) == [u(3)])
        #expect(kinds(changes) == ["removed_step"])
    }

    @Test func removingAnEarlierStepIsNotAMove() {
        #expect(kinds(devs(plan(), Array(plan().dropFirst()))) == ["removed_step"])
    }

    @Test func editsOfEveryField() {
        let b = plan()
        let duration = devs(b, editChild(b, 1, 0) { $0.duration = "8:00" })
        #expect(duration.count == 1 && duration[0].kind == .other && duration[0].plannedCardioStepId == u(3))
        #expect(kinds(duration) == ["edited_step"])
        #expect(field(duration.first, "duration_s", "from") == .number(300))
        #expect(field(duration.first, "duration_s", "to") == .number(480))
        #expect(field(devs(b, editChild(b, 1, 0) { $0.distance = "1.5" }).first, "distance_m", "to") == .number(1500))
        let targets = devs(b, editChild(b, 1, 0) { $0.targets = [DraftTarget(low: "2", high: "3")] })
        #expect(
            field(targets.first, "targets", "from")
                == .array([target(.paceSPerKm, 240, 255), target(.hrZone, 4, 5)]))
        #expect(field(targets.first, "targets", "to") == .array([target(.hrZone, 2, 3)]))
        #expect(field(devs(b, edit(b, 1) { $0.repeatCount = "4" }).first, "repeat_count", "to") == .number(4))
        #expect(field(devs(b, edit(b, 0) { $0.notes = "hard" }).first, "notes", "from") == .string("easy"))
        #expect(
            field(devs(b, edit(b, 0) { $0.stepType = .known(.active) }).first, "step_type", "to") == .string("active"))
        let other = devs(b, edit(b, 0) { $0.exerciseId = u(77) }, sport: "other")
        #expect(field(other.first, "exercise_id", "from") == .null)
        #expect(field(other.first, "exercise_id", "to") == .string(u(77).wire))
    }

    @Test func storesMetresAndSecondsPerKmWhateverTheUnit() {
        let b = plan(mi)
        let after = editChild(b, 1, 0) {
            $0.distance = "1"
            $0.targets = [DraftTarget(metric: .known(.paceSPerKm), low: "8:00", high: "8:30")]
        }
        let changes = devs(b, after, units: mi)
        #expect(field(changes.first, "distance_m", "to") == .number(1609.3))
        #expect(field(changes.first, "targets", "to") == .array([target(.paceSPerKm, 298.3, 316.9)]))
    }

    @Test func onlyAShorterDurationIsShortened() {
        let b = plan()
        #expect(devs(b, editChild(b, 1, 0) { $0.duration = "4:00" }).first?.kind == .shortenedDuration)
        #expect(devs(b, editChild(b, 1, 0) { $0.duration = "6:00" }).first?.kind == .other)
        let mixed = editChild(b, 1, 0) {
            $0.duration = "4:00"
            $0.distance = "1"
        }
        #expect(devs(b, mixed).first?.kind == .other)
    }

    @Test func equalStoredValuesAreNoChange() {
        let b = plan()
        #expect(devs(b, editChild(b, 1, 0) { $0.duration = "05:00" }).isEmpty)
        #expect(devs(b, b).isEmpty)
    }

    @Test func aMoveAtTheTopReportsOneStep() {
        let b = plan()
        let changes = devs(b, [b[0], b[2], b[1]])
        #expect(changes.count == 1 && changes[0].kind == .other && changes[0].plannedCardioStepId == u(5))
        #expect(kinds(changes) == ["moved_step"])
        #expect(changes[0].details["from_position"] == .number(4) && changes[0].details["to_position"] == .number(1))
    }

    @Test func aMoveIntoARepeatAndOutOfIt() {
        let b = plan()
        let into = [b[0], edit(b, 1) { $0.children.append(b[2]) }[1]]
        let entered = devs(b, into)
        #expect(entered.map(\.plannedCardioStepId) == [u(5)])
        #expect(entered[0].details["from_position"] == .number(4) && entered[0].details["to_position"] == .number(4))
        let out = [b[0], edit(b, 1) { $0.children.removeLast() }[1], b[1].children[1], b[2]]
        let left = devs(b, out)
        #expect(left.map(\.plannedCardioStepId) == [u(4)] && kinds(left) == ["moved_step"])
        #expect(left[0].details["from_position"] == .number(3) && left[0].details["to_position"] == .number(3))
    }

    @Test func aMovedAndEditedStepHasTwoChanges() {
        let b = plan()
        var cooldown = b[2]
        cooldown.duration = "10:00"
        #expect(kinds(devs(b, [b[0], cooldown, b[1]])) == ["moved_step", "edited_step"])
    }

    @Test func anAddedStepAlsoInsideAPlannedRepeat() {
        let b = plan()
        let added = devs(b, b + [mk(105, type: .cooldown, duration: "10:00")])
        #expect(added.count == 1 && added[0].kind == .other && added[0].plannedCardioStepId == nil)
        #expect(
            added[0].details["step"]
                == .object([
                    "step_type": .string("cooldown"), "duration_s": .number(600), "distance_m": .null,
                    "repeat_count": .null,
                ]))
        #expect(kinds(devs(b, edit(b, 1) { $0.children.append(mk(106)) })) == ["added_step"])
    }

    @Test func anAlreadyAddedStepRecordsNothing() {
        let b = plan() + [mk(107), mk(108, duration: "1:00")]
        #expect(devs(b, edit(b, 3) { $0.duration = "9:00" }).isEmpty)
        #expect(devs(b, b.filter { $0.key != u(107) }).isEmpty)
        #expect(devs(b, Array(b.prefix(3)) + [b[4], b[3]]).isEmpty)
    }

    @Test func trimsTheReason() {
        let b = plan()
        let after = Array(b.prefix(2))
        #expect(devs(b, after, reason: "  too tired  ").first?.reason == "too tired")
        #expect(devs(b, after, reason: "   ").first?.reason == nil)
        #expect(devs(b, after, reason: nil).first?.reason == nil)
        let ids = SessionSteps.deviations(
            before: b, after: after, reason: nil, sport: "run", units: km, planned: planned, newId: { u(900) })
        #expect(ids.map(\.id) == [u(900)])
    }

    @Test func passesTheFinishPayloadRules() {
        let b = plan()
        let after = [mk(), edit(b, 0) { $0.duration = "5:00" }[0], b[2]]
        var log = emptyLog()
        log.deviations = devs(b, after)
        #expect(log.deviations.count > 2)
        #expect(FinishCheck.problems(log.finishLog()).isEmpty)
    }
}

struct NeedsReasonTests {
    private func needs(_ before: [DraftStep], _ after: [DraftStep]) -> Bool {
        SessionSteps.needsReason(before: before, after: after, planned: planned)
    }

    @Test func trueForAPlannedStepRemovedMovedOrChanged() {
        let b = plan()
        #expect(needs(b, Array(b.dropFirst())))
        #expect(needs(b, [b[0], b[2], b[1]]))
        #expect(needs(b, editChild(b, 1, 0) { $0.duration = "8:00" }))
        #expect(needs(b, edit(b, 0) { $0.notes = "x" }))
    }

    @Test func falseForNoChangeOrOnlyAddedSteps() {
        let b = plan()
        #expect(!needs(b, b))
        #expect(!needs(b, b + [mk()]))
        let added = b + [mk()]
        #expect(!needs(added, edit(added, 3) { $0.duration = "9:00" }))
        #expect(!needs(added, Array(added.prefix(3))))
    }
}

struct LockedStepTests {
    private func locked(_ index: Int, _ steps: [DraftStep] = plan()) throws -> Set<UUID> {
        SessionSteps.lockedKeys(steps, intervals: try ivs(steps), currentIndex: index)
    }

    @Test func nothingIsLockedAtTheStart() throws {
        #expect(try locked(0).isEmpty)
    }

    @Test func aDoneStepIsLockedTheCurrentOneIsNot() throws {
        #expect(try locked(1) == [u(1)])
    }

    @Test func aRepeatPartWayThroughIsNotLocked() throws {
        #expect(try locked(4) == [u(1)])
    }

    @Test func aFinishedRepeatAndItsStepsAreLocked() throws {
        #expect(try locked(7) == [u(1), u(2), u(3), u(4)])
    }

    @Test func outOfRangeIndexesAreSafe() throws {
        #expect(try locked(99).count == 5)
        #expect(try locked(-3).isEmpty)
    }

    @Test func addedStepsAreFoundByKey() throws {
        #expect(try locked(1, [mk(109)] + plan()) == [u(109)])
    }
}

struct RemapCurrentTests {
    private let b = plan()

    @Test func nothingChangedKeepsTheIndex() throws {
        for index in [0, 3, 7] {
            #expect(SessionSteps.remapCurrent(try ivs(b), try ivs(b), currentIndex: index) == index)
        }
    }

    @Test func anEarlierStepRemovedKeepsTheSameStep() throws {
        let after = try ivs(Array(b.dropFirst()))
        #expect(SessionSteps.remapCurrent(try ivs(b), after, currentIndex: 7) == 6)
        #expect(after[6].key == u(5).wire)
    }

    @Test func aStepAddedBeforeKeepsTheCurrentStep() throws {
        #expect(SessionSteps.remapCurrent(try ivs(b), try ivs([mk()] + b), currentIndex: 2) == 3)
    }

    @Test func theCurrentStepRemovedMakesTheNextOneCurrent() throws {
        let without = try ivs(Array(b.prefix(2)))
        #expect(SessionSteps.remapCurrent(try ivs(b), without, currentIndex: 0) == 0)
        let dropped = try ivs(Array(b.dropFirst()))
        let at = SessionSteps.remapCurrent(try ivs(b), dropped, currentIndex: 0)
        #expect(dropped[at].key == "\(u(3).wire):1")
    }

    @Test func removingTheCurrentLastStepGivesTheLength() throws {
        let after = try ivs(Array(b.prefix(2)))
        #expect(SessionSteps.remapCurrent(try ivs(b), after, currentIndex: 7) == after.count)
    }

    @Test func aRepeatCountBelowTheRoundMovesPastIt() throws {
        let after = try ivs(edit(b, 1) { $0.repeatCount = "2" })
        #expect(after[SessionSteps.remapCurrent(try ivs(b), after, currentIndex: 5)].key == u(5).wire)
        #expect(after[SessionSteps.remapCurrent(try ivs(b), after, currentIndex: 3)].key == "\(u(3).wire):2")
    }

    @Test func pastTheEndStaysDoneOrBecomesTheFirstAddedStep() throws {
        #expect(SessionSteps.remapCurrent(try ivs(b), try ivs(b), currentIndex: 8) == 8)
        let after = try ivs(b + [mk(110)])
        #expect(SessionSteps.remapCurrent(try ivs(b), after, currentIndex: 8) == 8)
        #expect(after[8].key == u(110).wire)
    }
}

struct SessionStepChangeTextTests {
    private func described(_ before: [DraftStep], _ after: [DraftStep], _ units: Units = km) -> [String?] {
        devs(before, after, reason: nil, units: units).map {
            SessionText.describeStepChange(
                $0.details, distanceUnit: units.distance, paceUnit: units.pace, sport: "run")
        }
    }

    @Test func removedAddedAndMoved() {
        let b = plan()
        #expect(described(b, Array(b.prefix(2))) == ["Removed Cool-down 5:00"])
        #expect(described(b, b + [mk(type: .cooldown, duration: "10:00")]) == ["Added Cool-down 10:00"])
        #expect(described(b, [b[0], b[2], b[1]]) == ["Moved Cool-down 5:00"])
        #expect(described(b, edit(b, 1) { $0.children.removeLast() }) == ["Removed Recovery 1:30"])
    }

    @Test func durationsDistancesAndRepeats() {
        let b = plan()
        #expect(described(b, editChild(b, 1, 0) { $0.duration = "8:00" }) == ["Active: 5:00 → 8:00"])
        #expect(described(b, editChild(b, 1, 0) { $0.distance = "1.5" }) == ["Active: 1.2 km → 1.5 km"])
        #expect(described(b, edit(b, 1) { $0.repeatCount = "4" }) == ["Repeat: 3× → 4×"])
        #expect(described(b, edit(b, 0) { $0.notes = "hard" }) == ["Warm-up: Notes changed"])
        #expect(described(b, edit(b, 0) { $0.stepType = .known(.active) }) == ["Warm-up: Type Warm-up → Active"])
    }

    @Test func targetsUseThePaceUnit() throws {
        let b = plan(mi)
        let out = described(b, editChild(b, 1, 0) { $0.targets = [DraftTarget(low: "2", high: "3")] }, mi)
        let text = try #require(out.first ?? nil)
        #expect(text.hasPrefix("Active: Targets Pace "))
        #expect(text.hasSuffix(" /mi, HR Zone 4–5 → HR Zone 2–3"))
    }

    @Test func miles() {
        let b = plan(mi)
        #expect(described(b, editChild(b, 1, 0) { $0.distance = "1" }, mi) == ["Active: 0.75 mi → 1.00 mi"])
    }

    @Test func aSwimShowsMetres() {
        let details: [String: JSONValue] = [
            "change": .string("removed_step"),
            "step": .object(["step_type": .string("active"), "duration_s": .null, "distance_m": .number(400)]),
        ]
        func text(_ sport: String) -> String? {
            SessionText.describeStepChange(details, distanceUnit: .mi, paceUnit: .mi, sport: sport)
        }
        #expect(text("swim") == "Removed Active 400 m")
        #expect(text("run") == "Removed Active 0.25 mi")
    }

    @Test func malformedDetailsGiveNil() {
        let step = JSONValue.object(["step_type": .string("active")])
        let bad: [[String: JSONValue]] = [
            [:], ["change": .string("removed_step")], ["change": .string("removed_step"), "step": .object([:])],
            ["change": .string("nope"), "step": step], ["change": .string("edited_step"), "step": step],
            ["change": .string("edited_step"), "step": step, "fields": .object(["duration_s": .number(5)])],
            [
                "change": .string("edited_step"), "step": step,
                "fields": .object(["bogus": .object(["from": .number(1), "to": .number(2)])]),
            ],
            ["change": .string("edited_step"), "step": step, "fields": .object([:])],
        ]
        for details in bad {
            #expect(
                SessionText.describeStepChange(details, distanceUnit: .km, paceUnit: .km, sport: "run") == nil,
                "\(details)")
        }
    }
}

/// `applyStepRound` of the web app is `SessionLog.applyStepEdit`.
struct ApplyStepEditTests {
    private let now = moment("2026-11-03T10:05:00Z")

    @Test func setsStepsAndAppendsTheChangesOnce() throws {
        var log = cardioLog()
        let b = log.draftSteps
        let after = editChild(b, 1, 0) { $0.duration = "8:00" }
        try log.applyStepEdit(before: b, after: after, reason: "legs", now: now)
        #expect(log.steps == after && log.deviations.count == 1)
        #expect(log.deviations[0].reason == "legs" && log.deviations[0].plannedCardioStepId == u(3))
        #expect(SessionSteps.isStepChange(log.deviations[0].details))
        #expect(FinishCheck.problems(log.finishLog(steps: try log.finishSteps())).isEmpty)
        try log.applyStepEdit(before: after, after: after + [mk()], reason: nil, now: now)
        #expect(log.deviations.count == 2)
        #expect(FinishCheck.problems(log.finishLog(steps: try log.finishSteps())).isEmpty)
    }

    @Test func noChangeLeavesTheLog() throws {
        var log = cardioLog()
        let b = log.draftSteps
        let old = log
        try log.applyStepEdit(before: b, after: b, reason: "x", now: now)
        #expect(log == old && log.steps == nil)
    }

    @Test func editingOnlyAnAddedStepRecordsNothing() throws {
        var log = cardioLog()
        let b = log.draftSteps + [mk()]
        let after = edit(b, 3) { $0.duration = "3:00" }
        try log.applyStepEdit(before: b, after: after, reason: nil, now: now)
        #expect(log.steps == after && log.deviations.isEmpty)
    }

    @Test func aSessionStartedWithoutStepsGetsItsFirstWithoutAReason() throws {
        var log = cardioLog([])
        #expect(log.draftSteps.isEmpty)
        let after = [
            mk(111, type: .warmup, duration: "5:00"),
            mk(
                112, type: .repeat, rounds: "2", duration: "",
                children: [mk(113), mk(114, type: .recovery, duration: "1:00")]),
        ]
        #expect(!SessionSteps.needsReason(before: [], after: after, planned: []))
        try log.applyStepEdit(before: [], after: after, reason: nil, now: now)
        #expect(log.steps == after)
        #expect(kinds(log.deviations) == ["added_step", "added_step", "added_step", "added_step"])
        #expect(log.intervals.count == 5)
        #expect(FinishCheck.problems(log.finishLog(steps: try log.finishSteps())).isEmpty)
    }

    @Test func otherChangesAreKept() throws {
        var log = cardioLog()
        log.addDeviation(LogDeviation(id: u(600), kind: .other, reason: "n"))
        let b = log.draftSteps
        try log.applyStepEdit(before: b, after: Array(b.dropFirst()), reason: "r", now: now)
        #expect(log.deviations.first?.id == u(600) && log.deviations.count == 2)
    }

    @Test func anInvalidDraftChangesNothing() {
        var log = cardioLog()
        let b = log.draftSteps
        let old = log
        #expect(throws: StepProblems.self) {
            try log.applyStepEdit(before: b, after: b + [mk(distance: "abc")], reason: nil, now: now)
        }
        #expect(log == old)
    }
}

struct RepeatCountErrorTests {
    private let b = plan()

    private func error(_ after: [DraftStep], at key: String) throws -> String? {
        let list = try ivs(b)
        let index = try #require(list.firstIndex { $0.key == key })
        return SessionSteps.repeatCountError(after, intervals: list, currentIndex: index)
    }

    @Test func refusesACountBelowTheCurrentRound() throws {
        let key = "\(u(3).wire):3"
        #expect(
            try error(edit(b, 1) { $0.repeatCount = "2" }, at: key)
                == "Repeat count can't be lower than the round you're on (3).")
        #expect(try error(edit(b, 1) { $0.repeatCount = "3" }, at: key) == nil)
        #expect(try error(edit(b, 1) { $0.repeatCount = "5" }, at: key) == nil)
    }

    @Test func allowsALowerCountEarlierAndOutsideRepeats() throws {
        let after = edit(b, 1) { $0.repeatCount = "1" }
        #expect(try error(after, at: "\(u(3).wire):1") == nil)
        #expect(try error(after, at: u(1).wire) == nil)
    }

    @Test func allowsRemovingTheCurrentStepOrItsRepeat() throws {
        let key = "\(u(4).wire):2"
        #expect(try error([b[0], b[2]], at: key) == nil)
        let removed = edit(b, 1) {
            $0.children.removeLast()
            $0.repeatCount = "1"
        }
        #expect(try error(removed, at: key) == nil)
    }
}

/// The `steps` of the finish payload (P30-1).
struct FinishStepsTests {
    private func sent(_ steps: [DraftStep]?, sport: String = "run") throws -> [FinishStep]? {
        var log = cardioLog(sport: sport)
        log.steps = steps
        return log.finishLog(steps: try log.finishSteps()).steps
    }

    @Test func sendsNoStepsWhileThereAreNone() throws {
        #expect(try sent(nil) == nil)
    }

    @Test func doesNotSendRowsWhenTheLogHasNoSteps() throws {
        let rows = try rowsOf(plan()).compactMap(\.finishStep)
        #expect(cardioLog().finishLog(steps: rows).steps == nil)
    }

    @Test func sendsTheFinalRows() throws {
        let after = edit(plan(), 1) { $0.repeatCount = "4" } + [mk(115, targets: [DraftTarget(low: "2", high: "3")])]
        let steps = try #require(try sent(after))
        let repeated = try #require(steps.first { $0.id == u(2).wire })
        #expect(repeated.repeatCount == 4 && repeated.stepType == .repeat && repeated.parentStepId == nil)
        #expect(steps.first { $0.id == u(3).wire }?.parentStepId == u(2).wire)
        let added = try #require(steps.first { $0.id == u(115).wire })
        #expect(added.position == 3 && added.durationS == 120)
        #expect(added.targets == [CardioTarget(metric: .known(.hrZone), low: 2, high: 3)])
    }

    @Test func sendsAnOtherStepsExercise() throws {
        #expect(try sent([mk(exercise: u(500))], sport: "other")?.first?.exerciseId == u(500))
    }

    @Test func sendsAnEmptyListWhenEveryStepWasRemoved() throws {
        #expect(try sent([]) == [])
    }

    @Test func refusesStepsThatCannotBeSent() {
        var log = cardioLog()
        log.steps = [mk(distance: "abc")]
        #expect(throws: StepProblems.self) { try log.finishSteps() }
        #expect(throws: SessionFinish.Refusal.self) { try SessionFinish.body(log, outcome: .completed) }
        log.info = LogSessionInfo(isStrength: false, startedAt: Instant(logging: moment("2026-11-03T10:00:00Z")))
        log.cardio = nil
        log.steps = []
        #expect(throws: StepProblems.self) { try log.finishSteps() }
    }
}

/// The locked move rules of `domain/plan/step-list.test.ts`, which the session editor uses.
struct LockedMoveTests {
    private func step(_ n: Int, _ type: StepType = .active, _ children: [DraftStep] = []) -> DraftStep {
        DraftStep(key: u(n), stepType: .known(type), repeatCount: type == .repeat ? "2" : "", children: children)
    }

    private func draft(_ steps: [DraftStep]) -> CardioDraft {
        CardioDraft(details: PlanDetails(title: "t", date: .epoch), sport: .run, steps: steps)
    }

    @Test func lockedStepsDoNotMoveAndNothingPassesThem() {
        let list = draft([step(1), step(2), step(3), step(4)])
        let locked: Set<UUID> = [u(1), u(2)]
        #expect(!list.canMove(u(1), by: 1, locked: locked) && !list.canMove(u(2), by: -1, locked: locked))
        #expect(!list.canRemove(u(1), locked: locked) && list.canRemove(u(3), locked: locked))
        #expect(!list.canMove(u(3), by: -1, locked: locked))
        #expect(list.canMove(u(4), by: -1, locked: locked) && list.canMove(u(3), by: 1, locked: locked))
    }

    @Test func aRepeatHoldingADoneStepIsFixed() {
        let list = draft([step(1, .repeat, [step(2), step(3)]), step(4)])
        let locked: Set<UUID> = [u(2)]
        #expect(!list.canMove(u(1), by: 1, locked: locked) && !list.canMove(u(4), by: -1, locked: locked))
        #expect(!list.canRemove(u(1), locked: locked))
        #expect(!list.canMove(u(3), by: -1, locked: locked))
    }

    @Test func joiningARepeat() {
        let list = draft([step(1, .repeat, [step(2)]), step(3), step(4, .repeat, [step(5)])])
        func into(_ locked: Set<UUID>) -> [Bool] {
            let found = list.repeatsNextTo(u(3), locked: locked)
            return [found.above, found.below]
        }
        #expect(into([]) == [true, true])
        #expect(into([u(1), u(2)]) == [false, true])
        #expect(into([u(5)]) == [true, false])
        #expect(into([u(2)]) == [true, true])
        #expect(into([u(3)]) == [false, false])
    }

    @Test func leavingARepeat() {
        let list = draft([step(1), step(2, .repeat, [step(3), step(4)]), step(5)])
        #expect(list.canShift(u(3), by: -1))
        #expect(!list.canShift(u(3), by: -1, locked: [u(1)]))
        #expect(list.canShift(u(4), by: 1, locked: [u(1)]))
        #expect(!list.canShift(u(4), by: 1, locked: [u(5)]))
        #expect(!list.canShift(u(3), by: -1, locked: [u(3)]))
        #expect(!list.canShift(u(4), by: -1, locked: [u(3)]))
        #expect(list.canShift(u(1), by: 1) && !list.canShift(u(1), by: -1))
    }
}
