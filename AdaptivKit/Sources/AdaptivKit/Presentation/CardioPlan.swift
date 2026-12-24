import Foundation

// Ports of `domain/sessions/step-tree.ts`, `intervals.ts`, `domain/plan/step-totals.ts`, the planned
// parts of `view-stats.ts`, the step and target text of `plan/format.ts` and `sessions/plan-step-list.tsx`.
// Stored steps arrive in any order: everything here orders them by parent and position.

/// A target of a step whose metric this build knows.
public struct PlanTarget: Sendable, Equatable {
    public let metric: TargetMetric
    public let low: Double
    public let high: Double

    public init(metric: TargetMetric, low: Double, high: Double) {
        self.metric = metric
        self.low = low
        self.high = high
    }

    /// The stored targets that pass the web app's schema; others are left out, as there.
    static func parse(_ targets: [CardioTarget]) -> [PlanTarget] {
        targets.compactMap { target in
            guard let metric = target.metric.value else { return nil }
            let range: ClosedRange<Double> =
                switch metric {
                case .hrZone: 1...5
                case .hrBpm: 30...230
                case .powerW: 0...2500
                case .cadenceRpm: 0...250
                case .paceSPerKm: 120...3000
                case .rpe: 1...10
                }
            guard target.low <= target.high, range.contains(target.low), range.contains(target.high) else {
                return nil
            }
            return PlanTarget(metric: metric, low: target.low, high: target.high)
        }
    }
}

/// One planned step as the list shows it; a repeat carries its steps, not expanded per round.
public struct StepNode: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let stepType: String
    public let repeatCount: Int?
    public let durationS: Int?
    public let distanceM: Double?
    public let notes: String?
    public let targets: [PlanTarget]
    /// The exercise's name when the step names one.
    public let movement: String?
    public let children: [StepNode]

    public init(
        id: UUID = UUID(), stepType: String, repeatCount: Int? = nil, durationS: Int? = nil,
        distanceM: Double? = nil, notes: String? = nil, targets: [PlanTarget] = [], movement: String? = nil,
        children: [StepNode] = []
    ) {
        self.id = id
        self.stepType = stepType
        self.repeatCount = repeatCount
        self.durationS = durationS
        self.distanceM = distanceM
        self.notes = notes
        self.targets = targets
        self.movement = movement
        self.children = children
    }
}

/// One step to do, with repeats unrolled. `round` counts from 1 inside its repeat.
public struct Interval: Sendable, Equatable {
    public let key: String
    public let stepType: String
    public let durationS: Int?
    public let distanceM: Double?
    public let notes: String?
    public let targets: [PlanTarget]
    public let round: Int?
    public let rounds: Int?
    public let movement: String?
}

/// A step's row: what it is on the left, its amount or targets on the right.
public struct StepRowText: Sendable, Equatable {
    public let left: String
    public let right: String
}

public struct PlannedCardioTotals: Sendable, Equatable {
    /// The stored total, else the sum of the steps; `CardioPlan.missing` when neither is known.
    public let duration: String
    /// Top-level steps.
    public let steps: Int
    public let distance: String
}

public enum CardioPlan {
    /// Shown for any value that is missing. A missing value is never shown as 0.
    public static let missing = "—"

    private static let unknownExercise = "Unknown exercise"

    private static func children(of id: UUID?, in steps: [CardioStep]) -> [CardioStep] {
        steps.filter { $0.parentStepId == id }.sorted { $0.position < $1.position }
    }

    private static func movement(_ step: CardioStep, _ names: [UUID: String]) -> String? {
        step.exerciseId.map { names[$0] ?? unknownExercise }
    }

    /// Top-level steps by position, each repeat's steps (by position) under it.
    public static func tree(_ steps: [CardioStep], names: [UUID: String] = [:]) -> [StepNode] {
        func node(_ step: CardioStep) -> StepNode {
            StepNode(
                id: step.id, stepType: step.stepType.rawValue, repeatCount: step.repeatCount,
                durationS: step.durationS, distanceM: step.distanceM, notes: step.notes,
                targets: PlanTarget.parse(step.targets), movement: movement(step, names),
                children: children(of: step.id, in: steps).map(node))
        }
        return children(of: nil, in: steps).map(node)
    }

    /// The steps in the order they are done: each repeat `repeat_count` times.
    public static func intervals(_ steps: [CardioStep], names: [UUID: String] = [:]) -> [Interval] {
        intervals(rows: steps.map(SessionStepRow.init), names: names)
    }

    /// The same for the rows of a running session, whose ids need not be UUIDs.
    public static func intervals(rows: [SessionStepRow], names: [UUID: String] = [:]) -> [Interval] {
        func interval(_ step: SessionStepRow, round: Int?, rounds: Int?) -> Interval {
            Interval(
                key: round.map { "\(step.id):\($0)" } ?? step.id, stepType: step.stepType.rawValue,
                durationS: step.durationS, distanceM: step.distanceM, notes: step.notes,
                targets: PlanTarget.parse(step.targets), round: round, rounds: rounds,
                movement: step.exerciseId.map { names[$0] ?? unknownExercise })
        }
        func children(of parent: String?) -> [SessionStepRow] {
            rows.filter { $0.parentStepId == parent }.sorted { $0.position < $1.position }
        }
        return children(of: nil).flatMap { step -> [Interval] in
            guard step.stepType.value == .repeat else { return [interval(step, round: nil, rounds: nil)] }
            let inner = children(of: step.id)
            let count = max(0, step.repeatCount ?? 0)
            return (0..<count).flatMap { round in inner.map { interval($0, round: round + 1, rounds: count) } }
        }
    }

    /// The step tree of a running session's rows.
    public static func tree(rows: [SessionStepRow], names: [UUID: String] = [:]) -> [StepNode] {
        func children(of parent: String?) -> [SessionStepRow] {
            rows.filter { $0.parentStepId == parent }.sorted { $0.position < $1.position }
        }
        func node(_ step: SessionStepRow) -> StepNode {
            StepNode(
                id: UUID(uuidString: step.id) ?? UUID(), stepType: step.stepType.rawValue,
                repeatCount: step.repeatCount, durationS: step.durationS, distanceM: step.distanceM,
                notes: step.notes, targets: PlanTarget.parse(step.targets),
                movement: step.exerciseId.map { names[$0] ?? unknownExercise },
                children: children(of: step.id).map(node))
        }
        return children(of: nil).map(node)
    }

    // MARK: - Totals

    /// The sum over the unrolled steps; nil when any step lacks it (a part would understate).
    static func sum(_ steps: [CardioStep], _ value: (CardioStep) -> Double?, skipsRest: Bool) -> Double? {
        var total = 0.0
        var leaves = 0
        for step in steps where step.stepType.value != .repeat {
            let parent = step.parentStepId.flatMap { id in steps.first { $0.id == id } }
            let times = parent.map { $0.repeatCount ?? 0 } ?? 1
            guard let amount = value(step) else {
                // A planned rest without a distance is standing still, not missing data.
                if skipsRest && step.stepType.value == .rest { continue }
                return nil
            }
            total += amount * Double(times)
            leaves += 1
        }
        return leaves == 0 ? nil : total
    }

    public static func durationSum(_ steps: [CardioStep]) -> Double? {
        sum(steps, { $0.durationS.map(Double.init) }, skipsRest: false)
    }

    public static func distanceSum(_ steps: [CardioStep]) -> Double? {
        sum(steps, { $0.distanceM }, skipsRest: true)
    }

    /// Port of `computeCardioDurationS`: nil as soon as one step has no time.
    public static func computedDuration(_ tree: [StepNode]) -> Int? {
        if tree.isEmpty { return nil }
        var total = 0
        for step in tree {
            if step.stepType == "repeat" {
                guard let inner = computedDuration(step.children), let count = step.repeatCount else { return nil }
                total += inner * count
            } else {
                guard let seconds = step.durationS else { return nil }
                total += seconds
            }
        }
        return total
    }

    public static func totals(
        _ steps: [CardioStep], plannedDurationS: Int?, distanceUnit: DistanceUnit = .km, sport: String? = nil
    ) -> PlannedCardioTotals {
        let duration = plannedDurationS.map(Double.init) ?? durationSum(steps)
        let distance = distanceSum(steps)
        return PlannedCardioTotals(
            duration: duration.map { DurationText.format(seconds: $0) } ?? missing,
            steps: steps.filter { $0.parentStepId == nil }.count,
            distance: distance.map { UnitFormat.formatSportDistance($0, sport: sport, distanceUnit) } ?? missing)
    }

    // MARK: - Text

    /// "Warm-up", "Recovery"...; an unknown type keeps its text.
    public static func stepTypeLabel(_ type: String) -> String {
        let labels = [
            "warmup": "Warm-up", "active": "Active", "recovery": "Recovery", "cooldown": "Cool-down",
            "repeat": "Repeat", "rest": "Rest",
        ]
        return labels[type] ?? type
    }

    /// As a step's title: "Warm up".
    public static func stepTitle(_ type: String) -> String {
        stepTypeLabel(type).replacingOccurrences(of: "-", with: " ")
    }

    /// "HR Zone 2–3", "Pace 7:30–8:00 /mi", "Power 200–220 W".
    public static func targetLine(_ target: PlanTarget, paceUnit: PaceUnit = .km) -> String {
        let parts = targetParts(target, paceUnit: paceUnit)
        return "\(parts.label) \(parts.amount)"
    }

    /// The web app's `formatTarget`: "HR Zone: 2–3", as the steps of a proposed plan read.
    public static func targetSummary(_ target: PlanTarget, paceUnit: PaceUnit = .km) -> String {
        let parts = targetParts(target, paceUnit: paceUnit)
        return "\(parts.label): \(parts.amount)"
    }

    private static func targetParts(_ target: PlanTarget, paceUnit: PaceUnit) -> (label: String, amount: String) {
        let isPace = target.metric == .paceSPerKm
        func text(_ value: Double) -> String {
            isPace ? UnitFormat.paceToInput(value, paceUnit) : JSNumber.string(value)
        }
        let label: String
        var unit = ""
        switch target.metric {
        case .hrZone: label = "HR Zone"
        case .hrBpm:
            label = "Heart rate"
            unit = " bpm"
        case .powerW:
            label = "Power"
            unit = " W"
        case .cadenceRpm:
            label = "Cadence"
            unit = " rpm"
        case .paceSPerKm:
            label = "Pace"
            unit = " /\(paceUnit.rawValue)"
        case .rpe: label = "RPE"
        }
        let range = target.low == target.high ? text(target.low) : "\(text(target.low))–\(text(target.high))"
        return (label, "\(range)\(unit)")
    }

    /// "10:00 · 2 km"; "" with neither.
    public static func amount(
        durationS: Int?, distanceM: Double?, distanceUnit: DistanceUnit = .km, sport: String? = nil
    ) -> String {
        [
            durationS.map { DurationText.format(seconds: Double($0)) },
            distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, distanceUnit) },
        ].compactMap { $0 }.joined(separator: " · ")
    }

    /// An active step reads "Run 800 m" with its targets on the right; others read their type, with
    /// amount and targets on the right.
    public static func rowText(
        _ step: StepNode, sport: String?, distanceUnit: DistanceUnit = .km, paceUnit: PaceUnit = .km
    ) -> StepRowText {
        let targets = step.targets.map { targetLine($0, paceUnit: paceUnit) }
        let type = stepTypeLabel(step.stepType)
        let isActive = step.stepType == "active"
        let verbs = ["run": "Run", "bike": "Ride", "swim": "Swim"]
        let name = step.movement ?? (isActive ? sport.flatMap { verbs[$0] } ?? type : type)
        let amount = amount(
            durationS: step.durationS, distanceM: step.distanceM, distanceUnit: distanceUnit, sport: sport)
        if isActive {
            return StepRowText(
                left: [name, amount].filter { !$0.isEmpty }.joined(separator: " "),
                right: targets.joined(separator: " · "))
        }
        return StepRowText(left: name, right: ([amount] + targets).filter { !$0.isEmpty }.joined(separator: " · "))
    }

    /// What is drawn over the chart's bars once the workout is done.
    public static func overlayNote(sport: String?) -> String {
        switch sport {
        case "run": "After the run, your Garmin pace is drawn over these bars."
        case "swim": "After the swim, your Garmin pace is drawn over these bars."
        case "bike": "After the ride, your Garmin data is drawn over these bars."
        default: "After the workout, your Garmin pace is drawn over these bars."
        }
    }
}
