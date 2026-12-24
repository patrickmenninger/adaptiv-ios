import Foundation

/// A set as the workout pages show it: big reps, the weight under them, then the effort.
public struct SetCell: Sendable, Equatable {
    /// "6" or "8–10"; nil when there are none.
    public let reps: String?
    /// "82.5 kg", or "Body".
    public let weight: String?
    /// "RPE 8".
    public let effort: String?
    /// Planned and not done.
    public let isRemoved: Bool

    public init(reps: String?, weight: String?, effort: String?, isRemoved: Bool = false) {
        self.reps = reps
        self.weight = weight
        self.effort = effort
        self.isRemoved = isRemoved
    }

    public init(_ set: PlannedSet, unit: WeightUnit, isBodyWeight: Bool) {
        self.init(
            reps: set.targetReps, repsMax: set.targetRepsMax, weightKg: set.targetWeightKg, rpe: set.targetRpe,
            unit: unit, isBodyWeight: isBodyWeight)
    }

    init(reps: Int?, repsMax: Int? = nil, weightKg: Double?, rpe: Double?, unit: WeightUnit, isBodyWeight: Bool) {
        self.init(
            reps: reps.map { low in repsMax.map { $0 == low ? "\(low)" : "\(low)–\($0)" } ?? "\(low)" },
            weight: weightKg.map { UnitFormat.formatWeight($0, unit) } ?? (isBodyWeight ? "Body" : nil),
            effort: rpe.map(Self.effort))
    }

    /// "45 kg × 8", then "RPE 8".
    public var lines: [String] {
        let main = [weight, reps].compactMap { $0 }.joined(separator: " × ")
        return [main.isEmpty ? nil : main, effort].compactMap { $0 }
    }

    public static func effort(_ rpe: Double) -> String { "RPE \(JSNumber.string(rpe))" }

    public var spoken: String {
        if isRemoved { return "Removed" }
        let parts = [reps.map { "\($0) reps" }, weight == "Body" ? "body weight" : weight, effort].compactMap { $0 }
        return parts.isEmpty ? "No target" : parts.joined(separator: ", ")
    }
}

/// A number with its unit, over what it is: "10" "min", "time".
public struct LabelledValue: Sendable, Equatable {
    public let value: String
    public let unit: String?
    public let label: String

    public init(value: String, unit: String? = nil, label: String) {
        self.value = value
        self.unit = unit
        self.label = label
    }
}

/// A step of a cardio plan as the workout page shows it.
public struct StepItem: Sendable, Equatable, Identifiable {
    public let id: UUID
    /// "Warm up", or the exercise.
    public let title: String
    /// Only of a repeat.
    public let rounds: Int?
    public let amounts: [LabelledValue]
    public let targets: [LabelledValue]
    public let notes: String?
    /// "Last time 5:01 /km".
    public let last: String?
    public let children: [StepItem]

    init(
        _ node: StepNode, sport: String?, distanceUnit: DistanceUnit, paceUnit: PaceUnit,
        last: [String: StepAverages]
    ) {
        id = node.id
        let isRepeat = node.stepType == "repeat"
        title = node.movement ?? CardioPlan.stepTitle(node.stepType)
        rounds = isRepeat ? node.repeatCount : nil
        amounts = isRepeat ? [] : Self.amounts(node, sport: sport, unit: distanceUnit)
        targets = isRepeat ? [] : node.targets.map { Self.target($0, paceUnit: paceUnit) }
        notes = node.notes.flatMap { $0.isEmpty ? nil : $0 }
        self.last = last[node.id.wire]?.text(sport: sport, paceUnit: paceUnit).map { "Last time \($0)" }
        children = node.children.map {
            StepItem($0, sport: sport, distanceUnit: distanceUnit, paceUnit: paceUnit, last: last)
        }
    }

    private static func amounts(_ node: StepNode, sport: String?, unit: DistanceUnit) -> [LabelledValue] {
        var values: [LabelledValue] = []
        if let seconds = node.durationS {
            values.append(
                seconds % 60 == 0 && seconds > 0
                    ? LabelledValue(value: "\(seconds / 60)", unit: "min", label: "time")
                    : LabelledValue(value: DurationText.format(seconds: Double(seconds)), label: "time"))
        }
        if let metres = node.distanceM {
            values.append(Self.split(UnitFormat.formatSportDistance(metres, sport: sport, unit), label: "distance"))
        }
        return values
    }

    /// "Zone 2" over "heart rate"; "4:50–5:00" over "pace per km".
    public static func target(_ target: PlanTarget, paceUnit: PaceUnit) -> LabelledValue {
        let isPace = target.metric == .paceSPerKm
        func text(_ value: Double) -> String {
            isPace ? UnitFormat.paceToInput(value, paceUnit) : JSNumber.string(value)
        }
        let (low, high) = (text(target.low), text(target.high))
        let range = low == high ? low : "\(low)–\(high)"
        return switch target.metric {
        case .hrZone: LabelledValue(value: "Zone \(range)", label: "heart rate")
        case .hrBpm: LabelledValue(value: range, unit: "bpm", label: "heart rate")
        case .powerW: LabelledValue(value: range, label: "watts")
        case .cadenceRpm: LabelledValue(value: range, unit: "rpm", label: "cadence")
        case .paceSPerKm: LabelledValue(value: range, label: "pace per \(paceUnit.rawValue)")
        case .rpe: LabelledValue(value: range, label: "effort, 1 to 10")
        }
    }

    /// "10 km" as "10" and "km".
    public static func split(_ text: String, label: String) -> LabelledValue {
        let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
        return LabelledValue(value: parts.first ?? text, unit: parts.count > 1 ? parts[1] : nil, label: label)
    }
}

/// What the same step did in the last session: averages of Garmin's laps.
public struct StepAverages: Sendable, Equatable, Codable {
    public let paceSPerKm: Double?
    public let powerW: Double?
    public let hrBpm: Double?

    /// What the sport is measured by: watts on the bike, else the pace; the heart rate when that is all.
    public func text(sport: String?, paceUnit: PaceUnit) -> String? {
        if sport == Sport.bike.rawValue, let powerW { return "\(JSNumber.string(JSNumber.round(powerW))) W" }
        if sport == Sport.run.rawValue || sport == Sport.swim.rawValue, let paceSPerKm {
            return UnitFormat.formatPace(paceSPerKm, paceUnit.forSport(sport))
        }
        return hrBpm.map { "\(JSNumber.string(JSNumber.round($0))) bpm" }
    }
}

extension CardioPlan {
    /// The steps of a page in the order they are written, repeats with their steps in them.
    static func items(
        _ tree: [StepNode], sport: String?, distanceUnit: DistanceUnit, paceUnit: PaceUnit,
        last: [String: StepAverages] = [:]
    ) -> [StepItem] {
        tree.map { StepItem($0, sport: sport, distanceUnit: distanceUnit, paceUnit: paceUnit, last: last) }
    }
}
