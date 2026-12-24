import Foundation

// Port of `domain/sessions/structure-chart.ts` and of the summary and caption of
// `components/structure-chart.tsx`: no progress states.

/// One bar per step in the order done: width is time, height the intensity of its target.
public enum StructureChart {
    public enum Kind: Sendable, Equatable {
        case warmup, work, recover, cooldown, other

        public init(stepType: String) {
            self =
                switch stepType {
                case "warmup": .warmup
                case "active": .work
                case "recovery", "rest": .recover
                case "cooldown": .cooldown
                default: .other
                }
        }
    }

    public struct Step: Sendable, Equatable {
        public let stepType: String
        public let durationS: Double?
        public let distanceM: Double?
        public let targets: [PlanTarget]
        /// The exercise of the step, if it has one.
        public let movement: String?

        public init(
            stepType: String, durationS: Double? = nil, distanceM: Double? = nil, targets: [PlanTarget] = [],
            movement: String? = nil
        ) {
            self.stepType = stepType
            self.durationS = durationS
            self.distanceM = distanceM
            self.targets = targets
            self.movement = movement
        }

        public init(_ interval: Interval) {
            self.init(
                stepType: interval.stepType, durationS: interval.durationS.map(Double.init),
                distanceM: interval.distanceM, targets: interval.targets, movement: interval.movement)
        }
    }

    public struct Bar: Sendable, Equatable {
        public let x: Double
        public let y: Double
        public let width: Double
        public let height: Double
        public let kind: Kind
        public let intensity: Double
        public let seconds: Double?
        public let estimated: Bool

        public var durationKnown: Bool { seconds != nil }
    }

    public struct Layout: Sendable, Equatable {
        public let width: Double
        public let height: Double
        public let bars: [Bar]
        public let totalS: Double?
        public let estimatedCount: Int
        public let unknownCount: Int
        /// Steps timed from the planned total (a part of `estimatedCount`).
        public let fromTotalCount: Int
    }

    /// A point of the line over the bars, in the layout's box.
    public struct Point: Sendable, Equatable {
        public let x: Double
        public let y: Double
        /// Seconds per km there; nil from a server that does not say.
        public let pace: Double?

        public init(x: Double, y: Double, pace: Double? = nil) {
            self.x = x
            self.y = y
            self.pace = pace
        }
    }

    /// What a held finger reads on each step's bar: "Active 2 of 6, 800 m, 4:50–5:00 /km".
    public static func readings(_ steps: [Step], sport: String?, unit: DistanceUnit, paceUnit: PaceUnit) -> [String] {
        let efforts = steps.filter { $0.stepType == "active" }.count
        var effort = 0
        return steps.map { step in
            var name = step.movement ?? CardioPlan.stepTitle(step.stepType)
            if step.stepType == "active" {
                effort += 1
                if efforts > 1, step.movement == nil { name += " \(effort) of \(efforts)" }
            }
            let length =
                step.durationS.flatMap { $0 > 0 ? WorkoutShape.length($0) : nil }
                ?? step.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, unit) }
            let target = step.targets.first.map { target -> String in
                let value = StepItem.target(target, paceUnit: paceUnit)
                return switch target.metric {
                case .paceSPerKm: "\(value.value) /\(paceUnit.rawValue)"
                case .powerW: "\(value.value) W"
                case .rpe: "RPE \(value.value)"
                default: [value.value, value.unit].compactMap { $0 }.joined(separator: " ")
                }
            }
            return [name, length, target].compactMap { $0 }.joined(separator: ", ")
        }
    }

    /// The server's line in the layout's box: `t` 0 to 1 is across the width, `y` 0 (bottom) to 1 (top
    /// of the bars). Outside values are clamped and a value that is no number is left out.
    public static func linePoints(_ line: [FinishedCardioView.PacePoint], in layout: Layout) -> [Point] {
        let area = layout.height - topPad
        return line.filter { $0.t.isFinite && $0.y.isFinite }.map {
            Point(x: clamp($0.t, 0, 1) * layout.width, y: layout.height - clamp($0.y, 0, 1) * area,
                pace: $0.paceSPerKm)
        }
    }

    public static let neutralIntensity = 0.25
    private static let minIntensity = 0.08
    private static let minWidthShare = 0.015
    private static let unknownWidthShare = 0.04
    public static let topPad = 8.0

    private static func target(_ step: Step, _ metric: TargetMetric) -> PlanTarget? {
        step.targets.first { $0.metric == metric }
    }

    private static func middle(_ target: PlanTarget) -> Double { (target.low + target.high) / 2 }

    /// The planned duration, else distance times the mean pace target (estimated), else unknown.
    public static func time(_ step: Step) -> (seconds: Double?, estimated: Bool) {
        if let duration = step.durationS, duration > 0 { return (duration, false) }
        if let distance = step.distanceM, distance > 0, let pace = target(step, .paceSPerKm), middle(pace) > 0 {
            return ((distance / 1000) * middle(pace), true)
        }
        return (nil, false)
    }

    private static func range(_ steps: [Step], _ metric: TargetMetric) -> (min: Double, max: Double)? {
        let values = steps.compactMap { target($0, metric).map(middle) }
        guard let low = values.min(), let high = values.max() else { return nil }
        return (low, high)
    }

    private static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(high, max(low, value))
    }

    /// 0...1 from the step's first usable target: pace, power, HR zone, HR, RPE.
    public static func intensities(_ steps: [Step]) -> [Double] {
        let pace = range(steps, .paceSPerKm)
        let power = range(steps, .powerW)
        let bpm = range(steps, .hrBpm)
        func byMax(_ value: Double, _ range: (min: Double, max: Double)?) -> Double {
            guard let range, range.max > 0 else { return neutralIntensity }
            return range.min == range.max ? 0.75 : clamp(value / range.max, minIntensity, 1)
        }
        return steps.map { step in
            if let own = target(step, .paceSPerKm), let pace {
                return pace.min == pace.max
                    ? 0.75 : 0.45 + 0.55 * ((pace.max - middle(own)) / (pace.max - pace.min))
            }
            if let own = target(step, .powerW) { return byMax(middle(own), power) }
            if let own = target(step, .hrZone) { return clamp(middle(own) / 5, 0.2, 1) }
            if let own = target(step, .hrBpm) { return byMax(middle(own), bpm) }
            if let own = target(step, .rpe) { return clamp(middle(own) / 10, minIntensity, 1) }
            return neutralIntensity
        }
    }

    /// Steps with no time share what is left of the planned total: by distance when all have one,
    /// else equally. Nil without a total, a remainder or such a step.
    public static func allocateRemainder(
        _ steps: [Step], times: [Double?], plannedTotalS: Double?
    ) -> [Double?]? {
        guard let plannedTotalS, plannedTotalS > 0 else { return nil }
        let unknown = steps.indices.filter { times[$0] == nil }
        if unknown.isEmpty { return nil }
        let remainder = plannedTotalS - times.reduce(0) { $0 + ($1 ?? 0) }
        if !(remainder > 0) { return nil }
        let distances = unknown.map { steps[$0].distanceM ?? 0 }
        let weights = distances.allSatisfy { $0 > 0 } ? distances : distances.map { _ in 1 }
        let total = weights.reduce(0, +)
        var result = [Double?](repeating: nil, count: steps.count)
        for (offset, index) in unknown.enumerated() {
            result[index] = (remainder * weights[offset]) / total
        }
        return result
    }

    public static func layout(
        _ steps: [Step], width: Double = 350, height: Double = 92, gap: Double? = nil,
        plannedTotalS: Double? = nil
    ) -> Layout {
        let count = steps.count
        let gap = gap ?? (count > 40 ? 0.5 : 2)
        let own = steps.map(time)
        let share = allocateRemainder(steps, times: own.map(\.seconds), plannedTotalS: plannedTotalS)
        let times = own.enumerated().map { index, time -> (seconds: Double?, estimated: Bool) in
            if let allocated = share?[index] { return (allocated, true) }
            return time
        }
        let known = times.reduce(0) { $0 + ($1.seconds ?? 0) }
        let knownCount = times.filter { $0.seconds != nil }.count
        let base = known > 0 ? known : 1
        let weights = times.map { time -> Double in
            guard let seconds = time.seconds else {
                return knownCount == 0 ? 1 : base * unknownWidthShare
            }
            return max(seconds, base * minWidthShare)
        }
        let sum = weights.reduce(0, +)
        let unit = count == 0 ? 0 : (width - gap * Double(count - 1)) / sum
        let area = height - topPad
        let levels = intensities(steps)
        var x = 0.0
        var bars: [Bar] = []
        for (index, step) in steps.enumerated() {
            let barWidth = weights[index] * unit
            let barHeight = max(levels[index] * area, 2)
            bars.append(
                Bar(
                    x: x, y: height - barHeight, width: barWidth, height: barHeight,
                    kind: Kind(stepType: step.stepType), intensity: levels[index], seconds: times[index].seconds,
                    estimated: times[index].estimated))
            x += barWidth + gap
        }
        return Layout(
            width: width, height: height, bars: bars, totalS: known > 0 ? known : nil,
            estimatedCount: times.filter(\.estimated).count,
            unknownCount: times.filter { $0.seconds == nil }.count,
            fromTotalCount: share?.compactMap { $0 }.count ?? 0)
    }

    /// The chart in words, for assistive technology.
    public static func summary(_ layout: Layout) -> String {
        let count = layout.bars.count
        let fromPace = layout.estimatedCount - layout.fromTotalCount
        let parts: [String?] = [
            "\(count) \(count == 1 ? "step" : "steps")",
            layout.totalS.map { "about \(DurationText.format(seconds: JSNumber.round($0)))" },
            layout.unknownCount > 0 ? "\(layout.unknownCount) without a known duration" : nil,
            fromPace > 0 ? "\(fromPace) timed from distance and pace" : nil,
            layout.fromTotalCount > 0 ? "\(layout.fromTotalCount) timed from the planned total" : nil,
        ]
        return "Workout structure: " + parts.compactMap { $0 }.joined(separator: ", ")
    }

    /// What the widths that are not planned times come from; "" when all are.
    public static func caption(_ layout: Layout) -> String {
        let parts: [String?] = [
            layout.unknownCount > 0 ? "Steps without a duration are drawn narrow, not to scale." : nil,
            layout.estimatedCount - layout.fromTotalCount > 0
                ? "Some widths are estimated from distance and pace." : nil,
            layout.fromTotalCount > 0 ? "Some widths are estimated from the planned total time." : nil,
        ]
        return parts.compactMap { $0 }.joined(separator: " ")
    }

    // MARK: - Axis labels

    public struct AxisLabels: Sendable, Equatable {
        public let start: String?
        public let middle: String?
        public let end: String?

        public init(start: String?, middle: String?, end: String?) {
            self.start = start
            self.middle = middle
            self.end = end
        }
    }

    /// The first step ("Warm-up 2 km"), the first repeat ("6 × 800 m · 1:30 recovery") and the last.
    public static func axisLabels(
        _ tree: [StepNode], unit: DistanceUnit = .km, sport: String? = nil
    ) -> AxisLabels {
        func amount(_ step: StepNode) -> String {
            if let distance = step.distanceM { return UnitFormat.formatSportDistance(distance, sport: sport, unit) }
            if let duration = step.durationS { return DurationText.format(seconds: Double(duration)) }
            return ""
        }
        func text(_ step: StepNode) -> String {
            [CardioPlan.stepTypeLabel(step.stepType), amount(step)].filter { !$0.isEmpty }.joined(separator: " ")
        }
        let first = tree.first
        let last = tree.count > 1 ? tree.last : nil
        var repeated: String?
        if let block = tree.first(where: { $0.stepType == "repeat" && $0.repeatCount != nil && !$0.children.isEmpty }),
            let count = block.repeatCount, let lead = block.children.first
        {
            let leadText = amount(lead).isEmpty ? CardioPlan.stepTypeLabel(lead.stepType) : amount(lead)
            let tail = block.children.dropFirst().map { child in
                [amount(child), CardioPlan.stepTypeLabel(child.stepType).lowercased()]
                    .filter { !$0.isEmpty }.joined(separator: " ")
            }
            repeated = (["\(count) × \(leadText)"] + tail).joined(separator: " · ")
        }
        return AxisLabels(
            start: first.flatMap { $0.stepType == "repeat" ? nil : text($0) },
            middle: repeated,
            end: last.flatMap { $0.stepType == "repeat" ? nil : text($0) })
    }
}
