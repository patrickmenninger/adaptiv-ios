import Foundation

// Ports of `domain/plan/cardio-step-summary.ts`, `step-preview.ts` and the live total of
// `cardio-builder.tsx`: what the builder shows while a workout is typed. Text that is not yet a valid
// number counts as missing, so nothing is invented.

/// What a step's card shows before it is opened.
public struct CardioStepSummary: Sendable, Equatable {
    /// The movement's name when the step has one, else the step type.
    public let title: String
    /// The step type, shown above the title when a movement is the title.
    public let typeLabel: String?
    /// "10:00 • 1.5 mi" as typed; "" when neither is typed.
    public let amount: String
    /// The first complete target in the user's units.
    public let target: String?

    /// "Active · 5:00 • 1 km · HR Zone 2", or "No duration or distance".
    public var detail: String {
        [typeLabel, amount.isEmpty ? "No duration or distance" : amount, target]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

public struct CardioPreviewTotals: Sendable, Equatable {
    /// Metres, only when every step has a distance.
    public let distanceM: Double?
    /// Seconds, only when every step has a time (its own, or distance times pace).
    public let seconds: Double?
    /// True when some step's time came from distance and pace.
    public let estimated: Bool
}

extension CardioDraft {
    public func summary(of step: DraftStep, units: Units, movement: String? = nil) -> CardioStepSummary {
        let type = CardioPlan.stepTypeLabel(step.stepType.rawValue)
        let duration: String
        if case .seconds(let seconds) = DurationText.parse(step.duration) {
            duration = DurationText.format(seconds: seconds)
        } else {
            duration = jsTrim(step.duration)
        }
        let typed = jsTrim(step.distance)
        let distance = typed.isEmpty ? "" : "\(typed) \(Self.distanceUnit(sport, units.distance).rawValue)"
        let amount = [duration, distance].filter { !$0.isEmpty }.joined(separator: " • ")
        let named = movement.map(jsTrim).flatMap { $0.isEmpty ? nil : $0 }
        let target = targets(of: step, units: units).first
            .map { CardioPlan.targetLine($0, paceUnit: units.pace.forSport(sport.rawValue)) }
        return CardioStepSummary(
            title: named ?? type, typeLabel: named == nil ? nil : type, amount: amount, target: target)
    }

    /// The targets with both values typed.
    private func targets(of step: DraftStep, units: Units) -> [PlanTarget] {
        step.targets.compactMap { target in
            guard let metric = target.metric.value,
                let low = number(target.low, loaded: target.loadedLow, isPace: target.isPace, units: units).value,
                let high = number(target.high, loaded: target.loadedHigh, isPace: target.isPace, units: units)
                    .value
            else { return nil }
            return PlanTarget(metric: metric, low: low, high: high)
        }
    }

    private func previewStep(_ step: DraftStep, units: Units) -> StructureChart.Step {
        var duration: Double?
        if case .seconds(let seconds) = DurationText.parse(step.duration), seconds > 0 { duration = seconds }
        let distance = metres(step, units: units).value.flatMap { $0 > 0 ? $0 : nil }
        return StructureChart.Step(
            stepType: step.stepType.rawValue, durationS: duration, distanceM: distance,
            targets: targets(of: step, units: units))
    }

    /// The steps in the order they are done, each repeat expanded. A count that is not a whole number
    /// of at least 1 shows as one round.
    public func previewSteps(units: Units) -> [StructureChart.Step] {
        steps.flatMap { step -> [StructureChart.Step] in
            guard step.isRepeat else { return [previewStep(step, units: units)] }
            let inner = step.children.filter { !$0.isRepeat }.map { previewStep($0, units: units) }
            var rounds = 1
            if let count = PlanNumber.parse(step.repeatCount).value, count == count.rounded(), count >= 1 {
                rounds = Int(min(count, Double(Self.maxRounds)))
            }
            return Array([[StructureChart.Step]](repeating: inner, count: rounds).joined())
        }
    }

    public static func previewTotals(_ steps: [StructureChart.Step]) -> CardioPreviewTotals {
        if steps.isEmpty { return CardioPreviewTotals(distanceM: nil, seconds: nil, estimated: false) }
        let distances = steps.compactMap(\.distanceM)
        let times = steps.map(StructureChart.time)
        let seconds = times.compactMap(\.seconds)
        return CardioPreviewTotals(
            distanceM: distances.count == steps.count ? distances.reduce(0, +) : nil,
            seconds: seconds.count == steps.count ? seconds.reduce(0, +) : nil,
            estimated: times.contains { $0.estimated })
    }

    /// "10 km · ~55 min": each part only when every step has it; nil with neither.
    public static func previewSummary(_ totals: CardioPreviewTotals, sport: Sport, unit: DistanceUnit) -> String? {
        var parts: [String] = []
        if let distance = totals.distanceM {
            parts.append(UnitFormat.formatSportDistance(distance, sport: sport.rawValue, unit))
        }
        if let seconds = totals.seconds {
            let minutes = JSNumber.round(seconds / 60)
            let text =
                minutes >= 60
                ? "\(JSNumber.string((minutes / 60).rounded(.down))) h "
                    + "\(DurationText.pad2(JSNumber.string(minutes.truncatingRemainder(dividingBy: 60)))) min"
                : "\(JSNumber.string(minutes)) min"
            parts.append((totals.estimated ? "~" : "") + text)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The sum of the typed durations; nil as soon as one step has none.
    public var typedStepSeconds: Double? {
        func total(_ steps: [DraftStep]) -> Double? {
            if steps.isEmpty { return nil }
            var sum = 0.0
            for step in steps {
                if step.isRepeat {
                    guard let inner = total(step.children), let count = PlanNumber.parse(step.repeatCount).value
                    else { return nil }
                    sum += inner * count
                } else {
                    guard case .seconds(let seconds) = DurationText.parse(step.duration) else { return nil }
                    sum += seconds
                }
            }
            return sum
        }
        return total(steps)
    }

    /// "Total: 45:00".
    public var totalLine: String {
        "Total: " + (typedStepSeconds.map { DurationText.format(seconds: $0) } ?? "— (every step needs a duration)")
    }

    /// The typed planned duration in seconds, when it is one; it is used instead of the step total.
    public var typedDurationS: Double? {
        guard let minutes = PlanNumber.parse(details.durationMinutes).value, minutes > 0 else { return nil }
        return details.durationSeconds.value
    }
}
