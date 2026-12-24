import Foundation
import Testing

@testable import AdaptivKit

/// Ports of `cardio-builder.test.ts`, `step-list.test.ts`, `step-preview.test.ts`,
/// `cardio-step-summary.test.ts` and the cardio cases of `plan-issues.test.ts`; then what the screen
/// does to a draft. What the server does with the payload (its duration rule) is not ported.
private let km = Units(weight: .kg, distance: .km, pace: .km)
private let mi = Units(weight: .lb, distance: .mi, pace: .mi)
private let day = CalendarDate("2026-11-03")!

private func uuid(_ number: Int) -> UUID {
    UUID(uuidString: "a0000000-0000-4000-8000-\(String(format: "%012d", number))")!
}

private func step(
    _ type: StepType = .active, count: String = "", duration: String = "", distance: String = "",
    notes: String = "", exercise: UUID? = nil, targets: [DraftTarget] = [], children: [DraftStep] = []
) -> DraftStep {
    DraftStep(
        stepType: .known(type), repeatCount: count, duration: duration, distance: distance, notes: notes,
        exerciseId: exercise, targets: targets, children: children)
}

private func repeated(_ count: String, _ children: [DraftStep]) -> DraftStep {
    step(.repeat, count: count, children: children)
}

private func target(_ metric: TargetMetric, _ low: String, _ high: String) -> DraftTarget {
    DraftTarget(metric: .known(metric), low: low, high: high)
}

private func draft(_ sport: Sport = .run, _ steps: [DraftStep]) -> CardioDraft {
    CardioDraft(details: PlanDetails(title: "Intervals", date: day), sport: sport, steps: steps)
}

private func inputSteps(_ value: CardioDraft, _ units: Units = km) throws -> [InputStep] {
    guard case .cardio(_, let steps) = try value.workout(units: units, names: [:]).workout.content else {
        Issue.record("not cardio")
        return []
    }
    return steps
}

private func problems(_ value: CardioDraft, _ units: Units = km) -> [String] {
    do {
        _ = try value.workout(units: units, names: [:])
        return []
    } catch {
        return error.lines
    }
}

/// A stored step as the API sends it.
private func row(
    _ id: Int, _ position: Int, parent: Int? = nil, type: String = "active", count: Int? = nil,
    duration: Int? = 60, distance: Double? = nil, targets: [[String: Any]] = [], notes: String? = nil,
    exercise: UUID? = nil
) -> [String: Any] {
    [
        "id": uuid(id).uuidString, "parent_step_id": parent.map { uuid($0).uuidString } ?? NSNull() as Any,
        "position": position, "step_type": type, "repeat_count": count ?? NSNull() as Any,
        "duration_s": duration ?? NSNull() as Any, "distance_m": distance ?? NSNull() as Any,
        "targets": targets, "notes": notes ?? NSNull() as Any,
        "exercise_id": exercise?.uuidString ?? NSNull() as Any,
    ]
}

private func pace(_ low: Double, _ high: Double) -> [String: Any] {
    ["metric": "pace_s_per_km", "low": low, "high": high]
}

private func plan(
    sport: String = "run", time: String? = nil, duration: Int? = nil, goal: UUID? = nil, phase: UUID? = nil,
    steps: [[String: Any]] = []
) throws -> WorkoutPlan {
    let object: [String: Any] = [
        "id": uuid(900).uuidString, "scheduled_date": "2026-11-03", "scheduled_time": time ?? NSNull() as Any,
        "original_scheduled_date": "2026-11-03", "kind": "cardio", "sport": sport, "title": "T",
        "instructions": NSNull(), "planned_duration_s": duration ?? NSNull() as Any,
        "goal_id": goal?.uuidString ?? NSNull() as Any, "phase_id": phase?.uuidString ?? NSNull() as Any,
        "status": "planned", "status_reason": NSNull(), "revision": 1, "origin": "user",
        "replaced_by_planned_workout_id": NSNull(), "template_id": NSNull(), "planned_exercises": [Any](),
        "planned_cardio_steps": steps,
    ]
    return try decoded(WorkoutPlan.self, from: JSONSerialization.data(withJSONObject: object))
}

/// Keys as words, a repeat as "R[a,b]".
private func shape(_ value: CardioDraft, _ names: [UUID: String]) -> [String] {
    value.steps.map { step in
        step.isRepeat
            ? "R[\(step.children.map { names[$0.key] ?? "?" }.joined(separator: ","))]" : names[step.key] ?? "?"
    }
}

struct CardioDraftTests {
    private static let intervals = draft(
        .run,
        [
            step(.warmup, duration: "10:00"),
            repeated(
                "4",
                [
                    step(duration: "3:00", targets: [target(.paceSPerKm, "4:00", "4:15"), target(.hrZone, "4", "5")]),
                    step(.recovery, duration: "1:30"),
                ]),
            step(.cooldown, duration: "5:00"),
        ])

    // MARK: - cardio-builder.test.ts

    @Test func theRepeatItsStepsAndPaceTargetsAreSentInSeconds() throws {
        let workout = try Self.intervals.workout(units: km, names: [:])
        #expect(workout.workout.plannedDurationS == nil)
        let steps = try inputSteps(Self.intervals)
        #expect(steps[1].repeatCount == 4)
        #expect(steps[1].children[0].targets[0] == CardioTarget(metric: .known(.paceSPerKm), low: 240, high: 255))
        #expect(Self.intervals.typedStepSeconds == Double(600 + 4 * 270 + 300))
        #expect(draft(.run, [step(distance: "1")]).typedStepSeconds == nil)
        #expect(!problems(draft(.run, [step(duration: "5:75")])).isEmpty)
    }

    @Test func aStoredWorkoutIsRebuiltInOrderAndKeepsIds() throws {
        let stored = try plan(
            sport: "bike", time: "18:15:00",
            steps: [
                row(2, 1, parent: 10, type: "recovery"),
                row(10, 1, type: "repeat", count: 3, duration: nil),
                row(1, 0, parent: 10, targets: [pace(240, 255)]),
                row(11, 0, type: "warmup"),
            ])
        let value = CardioDraft(stored, units: km)
        #expect(value.details.time == "18:15")
        #expect(value.steps.map(\.rowId) == [uuid(11), uuid(10)])
        #expect(value.steps[1].children.map(\.rowId) == [uuid(1), uuid(2)])
        #expect(value.steps[1].children[0].targets[0].low == "4:00")
        #expect(value.steps[1].children[0].targets[0].high == "4:15")
        let steps = try inputSteps(value)
        #expect(steps[1].id == uuid(10))
        #expect(steps[1].children[1].id == uuid(2))
        #expect(CardioDraft(try plan(), units: km).details.time == "")
    }

    @Test func targetsThatFailTheSchemaAreLeftOutAndUnknownMetricsKept() throws {
        let stored = try plan(steps: [
            row(
                1, 0,
                targets: [
                    ["metric": "hr_zone", "low": 9, "high": 9], ["metric": "new_metric", "low": 1, "high": 2],
                    ["metric": "rpe", "low": 5, "high": 6],
                ])
        ])
        let value = CardioDraft(stored, units: km)
        #expect(value.steps[0].targets.map(\.metric.rawValue) == ["new_metric", "rpe"])
        #expect(try inputSteps(value)[0].targets.map(\.metric.rawValue) == ["new_metric", "rpe"])
    }

    @Test func movementsAreOnlyForOtherWorkouts() throws {
        let movement = uuid(50)
        var value = draft(.other, [step(duration: "0:30", exercise: movement), step(duration: "0:30")])
        #expect(try inputSteps(value).map(\.exerciseId) == [movement, nil])
        value.setSport(.run, unit: .km)
        #expect(try inputSteps(value).map(\.exerciseId) == [nil, nil])
        value.setSport(.swim, unit: .km)
        #expect(try inputSteps(value).map(\.exerciseId) == [nil, nil])
        // It stays in the form, so that going back to "other" restores it.
        value.setSport(.other, unit: .km)
        #expect(try inputSteps(value).map(\.exerciseId) == [movement, nil])

        let inRepeat = draft(.other, [step(.repeat, count: "3", exercise: movement, children: [step(duration: "0:20", exercise: movement)])])
        let steps = try inputSteps(inRepeat)
        #expect(steps[0].exerciseId == nil)
        #expect(steps[0].children[0].exerciseId == movement)

        let loaded = CardioDraft(try plan(sport: "other", steps: [row(1, 0, exercise: movement), row(2, 1)]), units: km)
        #expect(loaded.steps.map(\.exerciseId) == [movement, nil])
    }

    @Test func anEditKeepsThePhaseAndAnotherGoalDropsIt() throws {
        let stored = try plan(goal: uuid(60), phase: uuid(61))
        var value = CardioDraft(stored, units: km)
        #expect(try value.workout(units: km, names: [:]).phaseId == uuid(61))
        value.details.setGoal(uuid(62))
        #expect(try value.workout(units: km, names: [:]).phaseId == nil)
        #expect(try draft(.run, []).workout(units: km, names: [:]).phaseId == nil)
    }

    @Test func stepsMoveIntoAndOutOfRepeats() {
        func named(_ steps: [DraftStep], _ words: [(DraftStep, String)]) -> (CardioDraft, [UUID: String]) {
            (draft(.run, steps), Dictionary(words.map { ($0.0.key, $0.1) }, uniquingKeysWith: { first, _ in first }))
        }
        let (warm, a, cool, x) = (step(), step(), step(), step())
        let block = repeated("3", [a])
        let (value, names) = named([warm, block, cool, x], [(warm, "warm"), (a, "a"), (cool, "cool"), (x, "x")])
        #expect(value.repeatsNextTo(warm.key) == (false, true))
        #expect(value.repeatsNextTo(cool.key) == (true, false))
        #expect(value.repeatsNextTo(x.key) == (false, false))
        #expect(value.repeatsNextTo(block.key) == (false, false))

        var moved = value
        moved.remove(x.key)
        var into = moved
        into.moveIntoRepeat(warm.key, .below)
        #expect(shape(into, names) == ["R[warm,a]", "cool"])
        into = moved
        into.moveIntoRepeat(cool.key, .above)
        #expect(shape(into, names) == ["warm", "R[a,cool]"])
        into = moved
        into.moveIntoRepeat(warm.key, .above)
        #expect(shape(into, names) == ["warm", "R[a]", "cool"])

        let (b, c, d) = (step(), step(), step())
        let (full, more) = named(
            [warm, repeated("3", [b, c, d]), cool], [(warm, "warm"), (b, "a"), (c, "b"), (d, "c"), (cool, "cool")])
        func shifted(_ step: DraftStep, _ offset: Int) -> [String] {
            var value = full
            value.shift(step.key, by: offset)
            return shape(value, more)
        }
        #expect(shifted(b, -1) == ["warm", "a", "R[b,c]", "cool"])
        #expect(shifted(b, 1) == ["warm", "R[b,a,c]", "cool"])
        #expect(shifted(d, 1) == ["warm", "R[a,b]", "c", "cool"])
        #expect(shifted(warm, 1) == ["R[warm,a,b,c]", "cool"])
        #expect(shifted(cool, -1) == ["warm", "R[a,b,c,cool]"])
        #expect(shifted(warm, -1) == ["warm", "R[a,b,c]", "cool"])
        // The last step out takes the repeat with it.
        var one = value
        one.shift(a.key, by: 1)
        #expect(shape(one, names) == ["warm", "a", "cool", "x"])
        one = value
        one.shift(block.key, by: 1)
        #expect(shape(one, names) == ["warm", "cool", "R[a]", "x"])
    }

    @Test func durationsFillFromTheRight() {
        var typed: [String] = []
        var value = ""
        for key in ["1", "0", "0"] {
            value = DurationTyping.text(value + key)
            typed.append(value)
        }
        #expect(typed == ["0:01", "0:10", "1:00"])
        // Backspace removes the last digit.
        #expect(DurationTyping.text("1:0") == "0:10")
        #expect(DurationTyping.text("0:1") == "0:01")
        #expect(DurationTyping.text("0:0") == "")
        // Stored durations stay as they are shown, and parse back to the same seconds.
        for seconds in [1.0, 59, 60, 599, 3600, 3930, 5400] {
            let text = DurationText.format(seconds: seconds)
            #expect(DurationTyping.text(text) == text)
            #expect(DurationText.parse(text) == .seconds(seconds))
        }
        #expect(DurationText.parse(DurationTyping.text("75")) == .raw("0:75"))
    }

    @Test func paceTargetsTypedAsDigitsAndSavedPacesUnchanged() throws {
        let typed = draft(.run, [step(duration: "1:00", targets: [target(.paceSPerKm, DurationTyping.text("430"), DurationTyping.text("500"))])])
        #expect(try inputSteps(typed)[0].targets[0] == CardioTarget(metric: .known(.paceSPerKm), low: 270, high: 300))
        let miles = draft(.run, [step(duration: "1:00", targets: [target(.paceSPerKm, "7:30", "8:00")])])
        #expect(try inputSteps(miles, mi)[0].targets[0] == CardioTarget(metric: .known(.paceSPerKm), low: 279.6, high: 298.3))

        var zone = target(.hrZone, "1", "3")
        zone.setMetric(.rpe)
        #expect((zone.low, zone.high) == ("1", "3"))
        zone.setMetric(.paceSPerKm)
        #expect((zone.low, zone.high) == ("", ""))
        var paced = target(.paceSPerKm, "4:30", "5:00")
        paced.setMetric(.paceSPerKm)
        #expect(paced.low == "4:30")
        paced.setMetric(.hrZone)
        #expect((paced.low, paced.high) == ("", ""))
    }

    @Test func unreadableTimesAndPacesAreRefused() {
        let wrong = draft(.run, [step(duration: "1:00", targets: [target(.paceSPerKm, "7:75", "8:00")])])
        #expect(!problems(wrong, mi).isEmpty)
        for time in ["24:00", "7:30", "07:60"] {
            var value = draft(.run, [])
            value.details.time = time
            #expect(problems(value) == ["Enter a valid time."], "\(time)")
        }
    }

    @Test func unitsConvertAndSwimsStayInMetres() throws {
        let run = draft(.run, [step(duration: "10:00", distance: "1.5", targets: [target(.paceSPerKm, "7:30", "8:00")])])
        #expect(try inputSteps(run, mi)[0].distanceM == 2414)
        #expect(try inputSteps(draft(.run, [step(distance: "1.5")]))[0].distanceM == 1500)
        #expect(try inputSteps(draft(.swim, [step(distance: "1.5")]), mi)[0].distanceM == 1.5)
        #expect(CardioDraft.distanceLabel(.swim, .mi) == "Distance (m)")
        #expect(CardioDraft.distanceLabel(.run, .mi) == "Distance (mi)")
        #expect(CardioDraft.distanceLabel(.bike, .km) == "Distance (km)")
        #expect(DraftTarget.label(.paceSPerKm, pace: .mi) == "Pace (m:ss /mi)")
        #expect(DraftTarget.label(.hrZone, pace: .mi) == "HR Zone (1-5)")

        var swim = run
        swim.setSport(.swim, unit: .mi)
        #expect(swim.steps[0].distance == "2414")
        swim.setSport(.run, unit: .mi)
        #expect(swim.steps[0].distance == "1.5")
        var words = draft(.run, [repeated("2", [step(distance: "abc")])])
        words.setSport(.swim, unit: .km)
        #expect(words.steps[0].children[0].distance == "abc")
    }

    @Test func aStoredDistanceAndPaceSurviveDisplayAndSportRoundTrips() throws {
        // 800 m shows as 0.4971 mi, which is 799.9 m; 180 s/km shows as 4:50 /mi, which is 180.2.
        let stored = try plan(steps: [row(1, 0, duration: nil, distance: 800, targets: [pace(180, 190)])])
        var value = CardioDraft(stored, units: mi)
        #expect(value.steps[0].distance == "0.4971")
        let loaded = value.payload(units: mi)
        #expect(try inputSteps(value, mi)[0].distanceM == 800)
        #expect(try inputSteps(value, mi)[0].targets[0] == CardioTarget(metric: .known(.paceSPerKm), low: 180, high: 190))
        value.setSport(.swim, unit: .mi)
        #expect(value.steps[0].distance == "800")
        value.setSport(.run, unit: .mi)
        #expect(value.payload(units: mi) == loaded)
        value.steps[0].distance = "1"
        #expect(value.payload(units: mi) != loaded)
        value.steps[0].distance = " 0.4971 "
        #expect(value.payload(units: mi) == loaded)
    }

    @Test func aTypedPlannedDurationIsSentAndABlankOneIsNot() throws {
        var value = draft(.other, [step(duration: "10:00")])
        func sent() throws -> Int? { try value.workout(units: km, names: [:]).workout.plannedDurationS }
        for (typed, seconds) in [("45", 2700), ("1.5", 90), ("0.333", 20)] {
            value.details.durationMinutes = typed
            #expect(try sent() == seconds)
        }
        for sport in [Sport.run, .bike, .swim] {
            value.setSport(sport, unit: .km)
            #expect(try sent() == 20)
        }
        value.details.durationMinutes = "  "
        #expect(try sent() == nil)
        for wrong in ["abc", "0", "0.001", "1441"] {
            value.details.durationMinutes = wrong
            #expect(problems(value) == ["Planned duration must be between 1 second and 24 hours."], "\(wrong)")
        }
        value.details.durationMinutes = "1440"
        #expect(try sent() == 86_400)
    }

    @Test func aStoredDurationShowsOnlyWhenItIsNotTheStepTotal() throws {
        func shown(_ duration: Int?, sport: String = "other", _ steps: [[String: Any]]? = nil) throws -> String {
            CardioDraft(try plan(sport: sport, duration: duration, steps: steps ?? [row(1, 0, duration: 600)]), units: km)
                .details.durationMinutes
        }
        for sport in ["run", "bike", "swim", "other"] {
            #expect(try shown(2700, sport: sport) == "45")
            #expect(try shown(600, sport: sport) == "")
        }
        #expect(try shown(90) == "1.5")
        #expect(try shown(2700, []) == "45")
        #expect(try shown(20) == "0.3")
        #expect(try shown(nil) == "")
        let repeats = [row(10, 0, type: "repeat", count: 3, duration: nil), row(1, 0, parent: 10)]
        #expect(try shown(180, repeats) == "")
        // An untouched 20 s is sent as 20 s, not as the shown 0.3 minutes.
        let value = CardioDraft(try plan(duration: 20, steps: [row(1, 0, duration: 600)]), units: km)
        #expect(try value.workout(units: km, names: [:]).workout.plannedDurationS == 20)
    }

    // MARK: - step-list.test.ts (without locked steps)

    @Test func newStepsAndMoves() {
        #expect(DraftStep.blank(.repeat).repeatCount == "2")
        #expect(DraftStep.blank().repeatCount == "")
        #expect(DraftStep.blank().key != DraftStep.blank().key)

        let steps = [step(), step(), step(), step()]
        var value = draft(.run, steps)
        #expect(!value.canMove(steps[0].key, by: -1))
        #expect(value.canMove(steps[2].key, by: -1))
        #expect(!value.canMove(steps[3].key, by: 1))
        #expect(value.canMove(steps[1].key, by: 1))
        value.move(steps[0].key, by: 1)
        #expect(value.steps.map(\.key) == [steps[1].key, steps[0].key, steps[2].key, steps[3].key])
        value.move(steps[3].key, by: 1)
        #expect(value.steps.last?.key == steps[3].key)
        value.remove(steps[0].key)
        #expect(value.steps.count == 3)

        let children = [step(), step(), step()]
        var block = draft(.run, [repeated("2", children)])
        #expect(!block.canMove(children[0].key, by: -1))
        #expect(!block.canMove(children[2].key, by: 1))
        #expect(block.canMove(children[1].key, by: 1))
        block.move(children[2].key, by: -1)
        block.remove(children[0].key)
        #expect(block.steps[0].children.map(\.key) == [children[2].key, children[1].key])
    }

    @Test func stepsAreAddedAndRoundsCounted() throws {
        var value = draft(.run, [])
        let added = value.add(.repeat)
        let block = try #require(added)
        #expect(value.steps[0].children.map(\.stepType.value) == [.active, .recovery])
        #expect(value.steps[0].children[0].targets.map(\.metric.value) == [.paceSPerKm])
        let rest = value.add(.rest, toRepeat: block)
        let child = try #require(rest)
        #expect(value.step(child)?.targets == [])
        let (stray, nested) = (value.add(.active, toRepeat: UUID()), value.add(.repeat, toRepeat: block))
        #expect(stray == nil && nested == nil)
        value.duplicate(child)
        #expect(value.steps[0].children.count == 4)
        value.duplicate(block)
        #expect(value.steps.count == 2 && Set(value.steps.flatMap(\.children).map(\.key)).count == 8)
        value.steps[0].children.map(\.key).forEach { value.remove($0) }
        #expect(value.steps.count == 1)

        var rounds = repeated("", [])
        rounds.changeRounds(by: 1)
        #expect(rounds.repeatCount == "1")
        rounds.changeRounds(by: -1)
        #expect(rounds.repeatCount == "1")
        rounds.repeatCount = "100"
        rounds.changeRounds(by: 1)
        #expect(rounds.repeatCount == "100")
    }

    // MARK: - step-preview.test.ts

    @Test func thePreviewExpandsRepeatsAndTreatsHalfTypedValuesAsMissing() {
        let block = repeated("3", [step(distance: "0.8", targets: [target(.paceSPerKm, "3:00", "3:10")]), step(.recovery, duration: "1:30")])
        let out = draft(.run, [step(.warmup, distance: "2"), block]).previewSteps(units: km)
        #expect(out.count == 7)
        #expect(out[0].distanceM == 2000 && out[0].durationS == nil)
        #expect(out[1].distanceM == 800)
        #expect(out[1].targets == [PlanTarget(metric: .paceSPerKm, low: 180, high: 190)])
        #expect(out[2].durationS == 90 && out[2].distanceM == nil)

        let half = draft(.run, [step(duration: "5:7", distance: "abc", targets: [target(.paceSPerKm, "3:00", "")])])
            .previewSteps(units: km)[0]
        #expect(half.durationS == nil && half.distanceM == nil && half.targets.isEmpty)
        #expect(draft(.run, [step(distance: "0")]).previewSteps(units: km)[0].distanceM == nil)
        for count in ["", "2.5", "0"] {
            #expect(draft(.run, [repeated(count, [step(distance: "1")])]).previewSteps(units: km).count == 1)
        }
        #expect(draft(.swim, [step(distance: "400")]).previewSteps(units: km)[0].distanceM == 400)
    }

    @Test func thePreviewSumsOnlyWhenEveryStepHasTheValue() {
        func summary(_ steps: [DraftStep]) -> String? {
            let value = draft(.run, steps)
            return CardioDraft.previewSummary(
                CardioDraft.previewTotals(value.previewSteps(units: km)), sport: .run, unit: .km)
        }
        let paced = [
            step(distance: "5", targets: [target(.paceSPerKm, "5:00", "5:00")]),
            step(.cooldown, duration: "6:00", distance: "1"),
        ]
        #expect(CardioDraft.previewTotals(draft(.run, paced).previewSteps(units: km))
            == CardioPreviewTotals(distanceM: 6000, seconds: 1860, estimated: true))
        #expect(summary(paced) == "6 km · ~31 min")
        #expect(summary([step(duration: "10:00"), step(duration: "20:00")]) == "30 min")
        #expect(summary([step(duration: "10:00", distance: "2"), step(.recovery, duration: "1:30")]) == "12 min")
        #expect(summary([step(distance: "2")]) == "2 km")
        #expect(summary([]) == nil)
        #expect(CardioDraft.previewSummary(
            CardioPreviewTotals(distanceM: nil, seconds: 4500, estimated: false), sport: .run, unit: .km)
            == "1 h 15 min")
    }

    // MARK: - cardio-step-summary.test.ts

    @Test func aCardShowsTheTypedAmountAndTheFirstCompleteTarget() {
        func summary(_ value: DraftStep, _ sport: Sport = .run, _ units: Units = km, movement: String? = nil)
            -> CardioStepSummary
        {
            draft(sport, [value]).summary(of: value, units: units, movement: movement)
        }
        let warm = summary(step(.warmup))
        #expect(warm.title == "Warm-up" && warm.typeLabel == nil)
        let rowing = summary(step(), .other, movement: "Rowing")
        #expect(rowing.title == "Rowing" && rowing.typeLabel == "Active")
        #expect(summary(step(duration: "10:00", distance: "1.5"), .run, mi).amount == "10:00 • 1.5 mi")
        #expect(summary(step(distance: "5")).amount == "5 km")
        #expect(summary(step(duration: "5:00", distance: "400"), .swim, mi).amount == "5:00 • 400 m")
        #expect(summary(step()).amount == "")
        #expect(summary(step()).detail == "No duration or distance")

        let targets = [target(.hrZone, "", "3"), target(.hrZone, "2", "3"), target(.hrBpm, "140", "150")]
        #expect(summary(step(targets: targets)).target == "HR Zone 2–3")
        #expect(summary(step(targets: [target(.hrZone, "2", "")])).target == nil)
        #expect(summary(step(targets: [target(.paceSPerKm, "7:30", "8:00")]), .run, mi).target == "Pace 7:30–8:00 /mi")
        #expect(summary(step(targets: [target(.paceSPerKm, "5:00", "5:00")])).target == "Pace 5:00 /km")
    }

    // MARK: - plan-issues.test.ts (cardio)

    @Test func stepFieldsAreNamedInPlainWords() {
        let value = draft(.run, [step(duration: "0:00"), step(distance: "-1", notes: String(repeating: "n", count: 1001))])
        #expect(problems(value) == [
            "Step 1: duration must be between 1 second and 24 hours",
            "Step 2: distance must be more than 0",
            "Step 2: notes must be 1,000 characters or fewer",
        ])
    }

    @Test func childStepsRepeatRulesAndTargetsAreNamed() {
        let value = draft(.run, [
            repeated("0", [step(duration: "0:00")]),
            repeated("", []),
            step(targets: [target(.hrBpm, "10", "20"), target(.paceSPerKm, "0:10", "0:20"), target(.powerW, "300", "200")]),
        ])
        let lines = problems(value)
        for line in [
            "Step 1: repeat count must be a whole number from 1 to 100",
            "Step 1, step 1: duration must be between 1 second and 24 hours",
            "Step 2: A repeat needs a repeat count",
            "Step 2: A repeat needs at least one step",
            "Step 3, target 1: Heart rate must be between 30 and 230",
            "Step 3, target 2: Pace must be between 2:00 and 50:00 per km",
            "Step 3, target 3: the low value must not exceed the high value",
        ] {
            #expect(lines.contains(line), "\(line) in \(lines)")
        }
    }

    @Test func oneTypedValueIsLowAndHigh() throws {
        func targets(_ low: String, _ high: String, _ metric: TargetMetric = .hrZone) -> [DraftTarget] {
            [DraftStep(targets: [DraftTarget(metric: .known(metric), low: low, high: high)])].forSaving[0].targets
        }
        #expect(targets("", "").isEmpty)
        #expect(targets("2", "").map { [$0.low, $0.high] } == [["2", "2"]])
        #expect(targets("", "5:00", .paceSPerKm).map { [$0.low, $0.high] } == [["5:00", "5:00"]])
        #expect(targets("1", "2").map { [$0.low, $0.high] } == [["1", "2"]])
        // Shown as one value, and saved as it was.
        let loaded = [DraftStep(targets: [
            DraftTarget(
                metric: .known(.paceSPerKm), low: "4:50", high: "4:50",
                loadedLow: LoadedValue(display: "4:50", stored: 290.2), loadedHigh: LoadedValue(display: "4:50", stored: 290.2)),
            DraftTarget(
                metric: .known(.paceSPerKm), low: "4:50", high: "4:50",
                loadedLow: LoadedValue(display: "4:50", stored: 290.2), loadedHigh: LoadedValue(display: "4:50", stored: 290.4)),
        ])]
        #expect(loaded.forEditing[0].targets.map(\.high) == ["", "4:50"])
        #expect(loaded.forEditing.forSaving == loaded)
    }
}
