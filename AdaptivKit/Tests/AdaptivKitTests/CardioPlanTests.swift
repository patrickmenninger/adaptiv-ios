import Foundation
import Testing

@testable import AdaptivKit

/// A stored step, as the API sends it.
private func step(
    _ id: Int, _ type: String = "active", position: Int = 0, parent: Int? = nil, repeats: Int? = nil,
    duration: Int? = nil, distance: Double? = nil, targets: [[String: Any]] = [], exercise: Int? = nil,
    notes: String? = nil
) -> [String: Any] {
    func uuid(_ number: Int) -> String { "00000000-0000-4000-8000-\(String(format: "%012d", number))" }
    func value(_ optional: Any?) -> Any { optional ?? NSNull() }
    return [
        "id": uuid(id), "parent_step_id": value(parent.map(uuid)), "position": position, "step_type": type,
        "repeat_count": value(repeats), "duration_s": value(duration), "distance_m": value(distance),
        "notes": value(notes), "targets": targets, "exercise_id": value(exercise.map(uuid)),
    ]
}

private func steps(_ rows: [[String: Any]]) throws -> [CardioStep] {
    try decoded([CardioStep].self, from: JSONSerialization.data(withJSONObject: rows))
}

private func uuid(_ number: Int) throws -> UUID {
    try #require(UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))"))
}

/// Ports of `step-tree.test.ts`, `intervals.test.ts` and the planned parts of `view-stats.test.ts`.
struct CardioPlanTests {
    /// Stored in no order: children first, later positions first.
    private func unsorted() throws -> [CardioStep] {
        try steps([
            step(2, "recovery", position: 1, parent: 3, duration: 30),
            step(5, "cooldown", position: 2, duration: 60),
            step(3, "repeat", position: 1, repeats: 2),
            step(1, "active", position: 0, parent: 3, duration: 20),
            step(4, "warmup", position: 0, duration: 60),
        ])
    }

    @Test func treeIsOrderedByParentAndPosition() throws {
        let tree = CardioPlan.tree(try unsorted())
        #expect(tree.map(\.stepType) == ["warmup", "repeat", "cooldown"])
        #expect(tree[1].repeatCount == 2)
        #expect(tree[1].children.map(\.stepType) == ["active", "recovery"])
        #expect(CardioPlan.tree([]).isEmpty)
    }

    @Test func intervalsUnrollRepeats() throws {
        let intervals = CardioPlan.intervals(try unsorted())
        #expect(intervals.map(\.stepType) == ["warmup", "active", "recovery", "active", "recovery", "cooldown"])
        #expect(intervals.map(\.round) == [nil, 1, 1, 2, 2, nil])
        #expect(intervals.map(\.rounds) == [nil, 2, 2, 2, 2, nil])
        #expect(Set(intervals.map(\.key)).count == intervals.count)
        #expect(CardioPlan.intervals([]).isEmpty)
        let noCount = try steps([step(1, "repeat"), step(2, parent: 1)])
        #expect(CardioPlan.intervals(noCount).isEmpty)
    }

    @Test func movementsAreNamed() throws {
        let rows = try steps([
            step(1, position: 0, exercise: 9), step(2, position: 1, exercise: 8), step(3, position: 2),
        ])
        let names = [try uuid(9): "Burpee"]
        #expect(CardioPlan.tree(rows, names: names).map(\.movement) == ["Burpee", "Unknown exercise", nil])
        #expect(CardioPlan.intervals(rows, names: names).map(\.movement) == ["Burpee", "Unknown exercise", nil])
    }

    @Test func invalidTargetsAreLeftOut() throws {
        let rows = try steps([
            step(
                1,
                targets: [
                    ["metric": "hr_zone", "low": 2, "high": 3], ["metric": "nope", "low": 1, "high": 2],
                    ["metric": "rpe", "low": 8, "high": 6],
                ])
        ])
        #expect(CardioPlan.tree(rows)[0].targets == [PlanTarget(metric: .hrZone, low: 2, high: 3)])
    }

    @Test func totals() throws {
        let rows = try steps([
            step(1, position: 0, duration: 600, distance: 2000),
            step(2, position: 1, duration: 1800, distance: 800),
        ])
        #expect(
            CardioPlan.totals(rows, plannedDurationS: 2400)
                == PlannedCardioTotals(duration: "40:00", steps: 2, distance: "2.8 km"))
        let partial = try steps([step(1, distance: 100), step(2, position: 1, duration: 60)])
        #expect(
            CardioPlan.totals(partial, plannedDurationS: nil)
                == PlannedCardioTotals(duration: "—", steps: 2, distance: "—"))
        #expect(
            CardioPlan.totals([], plannedDurationS: nil)
                == PlannedCardioTotals(duration: "—", steps: 0, distance: "—"))
    }

    @Test func totalsMultiplyRepeatsAndSkipARestWithoutDistance() throws {
        let rows = try steps([
            step(1, "repeat", repeats: 3), step(2, parent: 1, duration: 60, distance: 400),
            step(3, "rest", position: 1, parent: 1, duration: 30),
        ])
        let totals = CardioPlan.totals(rows, plannedDurationS: nil)
        #expect(totals.duration == "4:30")
        #expect(totals.distance == "1.2 km")
        #expect(CardioPlan.computedDuration(CardioPlan.tree(rows)) == 270)
    }

    @Test func computedDurationIsNilWhenAStepHasNoTime() throws {
        #expect(CardioPlan.computedDuration([]) == nil)
        #expect(CardioPlan.computedDuration([StepNode(stepType: "active", distanceM: 400)]) == nil)
        #expect(CardioPlan.computedDuration([StepNode(stepType: "repeat", repeatCount: 2)]) == nil)
    }

    @Test func targetLines() {
        func line(_ metric: TargetMetric, _ low: Double, _ high: Double, _ unit: PaceUnit = .km) -> String {
            CardioPlan.targetLine(PlanTarget(metric: metric, low: low, high: high), paceUnit: unit)
        }
        #expect(line(.hrZone, 2, 3) == "HR Zone 2–3")
        #expect(line(.hrZone, 2, 2) == "HR Zone 2")
        #expect(line(.paceSPerKm, 300, 330) == "Pace 5:00–5:30 /km")
        #expect(line(.paceSPerKm, 300, 330, .mi) == "Pace 8:03–8:51 /mi")
        #expect(line(.hrBpm, 140, 150) == "Heart rate 140–150 bpm")
        #expect(line(.powerW, 200, 220) == "Power 200–220 W")
        #expect(line(.cadenceRpm, 85, 95) == "Cadence 85–95 rpm")
        #expect(line(.rpe, 6, 7) == "RPE 6–7")
    }

    @Test func rowTexts() {
        let ride = StepNode(
            stepType: "active", durationS: 600, distanceM: 1500, targets: [.init(metric: .rpe, low: 6, high: 6)])
        #expect(CardioPlan.rowText(ride, sport: "bike") == StepRowText(left: "Ride 10:00 · 1.5 km", right: "RPE 6"))
        let movement = StepNode(stepType: "active", movement: "Burpee")
        #expect(CardioPlan.rowText(movement, sport: "other") == StepRowText(left: "Burpee", right: ""))
        #expect(CardioPlan.rowText(StepNode(stepType: "active"), sport: nil).left == "Active")
        let rest = StepNode(stepType: "rest", durationS: 90)
        #expect(CardioPlan.rowText(rest, sport: "run") == StepRowText(left: "Rest", right: "1:30"))
    }

    @Test func overlayNote() {
        #expect(CardioPlan.overlayNote(sport: "run") == "After the run, your Garmin pace is drawn over these bars.")
        #expect(CardioPlan.overlayNote(sport: "swim") == "After the swim, your Garmin pace is drawn over these bars.")
        #expect(CardioPlan.overlayNote(sport: "bike") == "After the ride, your Garmin data is drawn over these bars.")
        for sport in ["other", nil] {
            #expect(
                CardioPlan.overlayNote(sport: sport)
                    == "After the workout, your Garmin pace is drawn over these bars.")
        }
    }
}

/// Ports of `structure-chart.test.ts`.
struct StructureChartTests {
    /// A server from before 24 December 2026 sends no pace with the line.
    @Test func theLineKnowsItsPaceOnlyIfTheServerSaysSo() throws {
        let layout = StructureChart.layout([.init(stepType: "active", durationS: 600)])
        let line = try decoded(
            [FinishedCardioView.PacePoint].self,
            from: Data(#"[{"t": 0, "y": 0.5}, {"t": 1, "y": 1, "paceSPerKm": 292}]"#.utf8))
        #expect(StructureChart.linePoints(line, in: layout).map(\.pace) == [nil, 292])
    }

    typealias Step = StructureChart.Step

    private func pace(_ seconds: Double) -> [PlanTarget] { [PlanTarget(metric: .paceSPerKm, low: seconds, high: seconds)] }
    private func target(_ metric: TargetMetric, _ low: Double, _ high: Double) -> [PlanTarget] {
        [PlanTarget(metric: metric, low: low, high: high)]
    }
    private func close(_ a: Double?, _ b: Double) -> Bool { abs((a ?? .infinity) - b) < 0.001 }

    @Test func kinds() {
        let kinds = ["warmup", "active", "recovery", "rest", "cooldown", "repeat"].map {
            StructureChart.Kind(stepType: $0)
        }
        #expect(kinds == [.warmup, .work, .recover, .recover, .cooldown, .other])
    }

    @Test func stepTimes() {
        #expect(StructureChart.time(Step(stepType: "active", durationS: 90)) == (90, false))
        let estimated = StructureChart.time(
            Step(stepType: "active", distanceM: 800, targets: target(.paceSPerKm, 180, 190)))
        #expect(estimated == (148, true))
        #expect(StructureChart.time(Step(stepType: "active", distanceM: 800)) == (nil, false))
    }

    @Test func intensities() {
        let paces = StructureChart.intensities([
            Step(stepType: "active", targets: pace(180)), Step(stepType: "active", targets: pace(300)),
        ])
        #expect(paces[0] == 1)
        #expect(close(paces[1], 0.45))
        #expect(StructureChart.intensities([Step(stepType: "active", targets: pace(200))]) == [0.75])
        let mixed = StructureChart.intensities([
            Step(stepType: "warmup", targets: target(.hrZone, 2, 2)),
            Step(stepType: "active", targets: target(.powerW, 200, 200)),
            Step(stepType: "active", targets: target(.powerW, 100, 100)),
            Step(stepType: "active", targets: target(.rpe, 6, 8)),
        ])
        #expect(close(mixed[0], 0.4))
        #expect(mixed[1] == 1)
        #expect(close(mixed[2], 0.5))
        #expect(close(mixed[3], 0.7))
        #expect(
            StructureChart.intensities([
                Step(stepType: "rest"), Step(stepType: "active", targets: target(.cadenceRpm, 90, 90)),
            ]) == [0.25, 0.25])
    }

    private var three: [Step] {
        [
            Step(stepType: "warmup", durationS: 600), Step(stepType: "active", durationS: 300, targets: pace(180)),
            Step(stepType: "cooldown", durationS: 300),
        ]
    }

    @Test func widthsFollowTime() {
        let layout = StructureChart.layout(three, width: 300, gap: 0)
        #expect(layout.bars.map { $0.width.rounded() } == [150, 75, 75])
        #expect(close(layout.bars[2].x + layout.bars[2].width, 300))
        #expect(layout.totalS == 1200)
        let tall = StructureChart.layout(three, height: 92)
        #expect(tall.bars.allSatisfy { close($0.y + $0.height, 92) })
        #expect(tall.bars[1].height > tall.bars[0].height)
    }

    @Test func unknownAndEstimatedDurations() {
        let layout = StructureChart.layout(
            [
                Step(stepType: "warmup", durationS: 600), Step(stepType: "active", distanceM: 400),
                Step(stepType: "active", distanceM: 800, targets: pace(300)),
            ], gap: 0)
        #expect(layout.unknownCount == 1)
        #expect(layout.estimatedCount == 1)
        #expect(!layout.bars[1].durationKnown)
        #expect(layout.bars[1].width > 0)
        #expect(layout.bars[1].width < layout.bars[0].width)
        #expect(StructureChart.summary(layout).contains("1 without a known duration"))
        #expect(StructureChart.caption(layout).hasPrefix("Steps without a duration are drawn narrow"))

        let none = StructureChart.layout([Step(stepType: "active"), Step(stepType: "active")], width: 100, gap: 0)
        #expect(none.bars.map(\.width) == [50, 50])
        #expect(none.totalS == nil)
        #expect(StructureChart.layout([]).bars.isEmpty)
    }

    @Test func plannedTotalRemainder() {
        let warmup = Step(stepType: "warmup", distanceM: 2000)
        let work = Step(stepType: "active", durationS: 600)
        let cooldown = Step(stepType: "cooldown", distanceM: 1000)
        let layout = StructureChart.layout([warmup, work, cooldown], width: 300, gap: 0, plannedTotalS: 1800)
        #expect(layout.bars.map { ($0.seconds ?? 0).rounded() } == [800, 600, 400])
        #expect(layout.bars[0].estimated)
        #expect(!layout.bars[1].estimated)
        #expect(layout.fromTotalCount == 2)
        #expect(layout.unknownCount == 0)
        #expect(layout.totalS == 1800)

        let equal = StructureChart.allocateRemainder(
            [Step(stepType: "warmup"), Step(stepType: "active", durationS: 100), Step(stepType: "cooldown", distanceM: 500)],
            times: [nil, 100, nil], plannedTotalS: 500)
        #expect(equal == [200, nil, 200])
        #expect(StructureChart.layout([warmup, work], plannedTotalS: nil).unknownCount == 1)
        let spent = StructureChart.layout([warmup, work], plannedTotalS: 600)
        #expect(spent.unknownCount == 1)
        #expect(spent.fromTotalCount == 0)
    }

    @Test func axisLabels() {
        let tree = [
            StepNode(stepType: "warmup", distanceM: 2000),
            StepNode(
                stepType: "repeat", repeatCount: 6,
                children: [StepNode(stepType: "active", distanceM: 800), StepNode(stepType: "recovery", durationS: 90)]
            ),
            StepNode(stepType: "cooldown", distanceM: 2000),
        ]
        #expect(
            StructureChart.axisLabels(tree)
                == .init(start: "Warm-up 2 km", middle: "6 × 800 m · 1:30 recovery", end: "Cool-down 2 km"))
        #expect(StructureChart.axisLabels([]) == .init(start: nil, middle: nil, end: nil))
        #expect(StructureChart.axisLabels([StepNode(stepType: "active", durationS: 600)]).end == nil)
    }
}

/// Ports of `formatSetSummary`, `formatRest` and `plannedStrengthStats` tests.
struct StrengthPlanTests {
    private func summary(
        _ reps: Int? = nil, _ max: Int? = nil, _ weight: Double? = nil, _ rpe: Double? = nil, _ unit: WeightUnit = .kg
    ) -> String {
        StrengthPlan.setSummary(reps: reps, repsMax: max, weightKg: weight, rpe: rpe, unit: unit)
    }

    @Test func setSummaries() {
        #expect(summary(5, 8, 100, 8) == "5–8 reps @ 100 kg · RPE 8")
        #expect(summary(5, nil, 100, nil, .lb) == "5 reps @ 220.5 lb")
        #expect(summary(5, 5) == "5 reps")
        #expect(summary(nil, nil, 40) == "@ 40 kg")
        #expect(summary() == "No targets")
        #expect(StrengthPlan.rest(120) == "Rest 2:00")
        #expect(StrengthPlan.rest(45) == "Rest 0:45")
    }

    @Test func plannedStats() {
        let stats = StrengthPlan.stats([[(5, 100), (5, nil)], [(nil, 20)]], unit: .kg)
        #expect(stats == PlannedStrengthStats(exercises: 2, sets: 3, volume: "500 kg"))
        #expect(StrengthPlan.stats([[(8, nil)]], unit: .kg).volume == "—")
        #expect(StrengthPlan.stats([[(Int?, Double?)]](), unit: .kg) == .init(exercises: 0, sets: 0, volume: "—"))
    }
}

/// Ports of `muscle-summary.test.ts`.
struct MuscleSummaryTests {
    typealias Block = MuscleSummary.Block
    private let bench = Block(exerciseName: "Bench", primary: [.chest], secondary: [.triceps, .shoulders], sets: 3)

    @Test func weighting() {
        let summary = MuscleSummary([bench])
        #expect(summary.rows.map(\.muscle) == [.chest, .shoulders, .triceps])
        #expect(summary.rows.map(\.weighted) == [3, 1.5, 1.5])
        #expect(!summary.isEmpty)
        #expect(summary.shade(.chest) == 1)
        #expect(abs(summary.shade(.triceps) - 0.65) < 0.001)
        #expect(summary.shade(.calves) == 0)
    }

    @Test func blocksAddUpAndUnknownsAreListedOnce() {
        let twice = MuscleSummary([bench, Block(exerciseName: "Bench", primary: [.chest], secondary: [], sets: 2)])
        #expect(twice.rows[0].primarySets == 5)
        let mystery = Block(exerciseName: "Mystery", primary: nil, secondary: nil, sets: 2)
        let summary = MuscleSummary([mystery, mystery, bench])
        #expect(summary.unknown == ["Mystery"])
        #expect(summary.rows.count == 3)
        let known = MuscleSummary([
            Block(exerciseName: "None", primary: [], secondary: [], sets: 2),
            Block(exerciseName: "Unused", primary: nil, secondary: nil, sets: 0),
        ])
        #expect(known.unknown == [])
    }

    @Test func bothListsCountAsPrimaryAndNoSetsIsEmpty() {
        let both = MuscleSummary([Block(exerciseName: "X", primary: [.chest], secondary: [.chest], sets: 4)])
        #expect(both.rows.map(\.weighted) == [4])
        #expect(both.rows[0].secondarySets == 0)
        #expect(MuscleSummary([]).isEmpty)
        #expect(MuscleSummary([Block(exerciseName: "X", primary: [.chest], secondary: [], sets: 0)]).isEmpty)
    }

    @Test func labels() {
        #expect(MuscleSummary.label(.lowerBack) == "Lower back")
        #expect(MuscleSummary.label(.chest) == "Chest")
    }
}

struct BodyFigureTests {
    @Test func everyPathOfTheFiguresIsRead() throws {
        let paths = [BodyFigure.silhouette] + (BodyFigure.front + BodyFigure.back).map(\.path)
        for path in paths {
            let elements = try #require(BodyFigure.elements(path))
            #expect(elements.first.map { if case .move = $0 { true } else { false } } == true)
            #expect(elements.last == .close)
        }
    }

    @Test func commands() {
        #expect(
            BodyFigure.elements("M1 2H3V4L5.5 6Q7 8 9 10C1 2 3 4 5 6Z") == [
                .move(x: 1, y: 2), .line(x: 3, y: 2), .line(x: 3, y: 4), .line(x: 5.5, y: 6),
                .quad(x1: 7, y1: 8, x: 9, y: 10), .curve(x1: 1, y1: 2, x2: 3, y2: 4, x: 5, y: 6), .close,
            ])
        #expect(BodyFigure.elements("M1 2A3 4") == nil)
        #expect(BodyFigure.elements("M1") == nil)
    }
}
