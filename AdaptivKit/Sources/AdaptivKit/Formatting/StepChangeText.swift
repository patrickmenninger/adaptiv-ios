import Foundation

// Port of `describeStepChange` of `domain/sessions/step-edits.ts`.

extension SessionText {
    /// "Removed Recovery 1:30", "Active: 5:00 → 8:00", "Added Cool-down 10:00". Nil when `details` is not
    /// a change to a cardio step that can be put in words.
    public static func describeStepChange(
        _ details: DeviationDetails, distanceUnit: DistanceUnit, paceUnit: PaceUnit, sport: String?
    ) -> String? {
        guard let change = details.change?.value, let step = details.step, let type = step.stepType else {
            return nil
        }
        let unit = UnitFormat.displayDistanceUnit(sport: sport, distanceUnit)
        let name = CardioPlan.stepTypeLabel(type.rawValue)
        func named(_ verb: String) -> String {
            let amount = [
                step.durationS.map { DurationText.format(seconds: $0) },
                step.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, unit) },
            ].compactMap { $0 }.joined(separator: " · ")
            return [verb, name, amount].filter { !$0.isEmpty }.joined(separator: " ")
        }
        switch change {
        case .removedStep: return named("Removed")
        case .movedStep: return named("Moved")
        case .addedStep: return named("Added")
        case .editedStep:
            guard let fields = details.fields, !fields.isEmpty else { return nil }
            // The order the database keeps an object's keys in, which the web app lists them in.
            let ordered = fields.sorted {
                ($0.key.utf8.count, $0.key) < ($1.key.utf8.count, $1.key)
            }
            var parts: [String] = []
            for (field, values) in ordered {
                guard let part = describeField(field, values, unit: unit, paceUnit: paceUnit, sport: sport) else {
                    return nil
                }
                parts.append(part)
            }
            return "\(name): \(parts.joined(separator: "; "))"
        }
    }

    private static func describeField(
        _ field: String, _ change: DeviationDetails.FieldChange, unit: DistanceUnit, paceUnit: PaceUnit,
        sport: String?
    ) -> String? {
        func number(_ value: DeviationDetails.FieldValue, _ text: (Double) -> String) -> String {
            if case .number(let number) = value { text(number) } else { "none" }
        }
        func both(_ text: (Double) -> String) -> String {
            "\(number(change.from, text)) → \(number(change.to, text))"
        }
        func targets(_ value: DeviationDetails.FieldValue) -> String? {
            guard case .targets(let list) = value else { return nil }
            if list.isEmpty { return "none" }
            let lines = list.compactMap { target in
                target.metric.value.map {
                    CardioPlan.targetLine(
                        PlanTarget(metric: $0, low: target.low, high: target.high), paceUnit: paceUnit)
                }
            }
            return lines.count == list.count ? lines.joined(separator: ", ") : nil
        }
        switch field {
        case "duration_s": return both { DurationText.format(seconds: $0) }
        case "distance_m": return both { UnitFormat.formatSportDistance($0, sport: sport, unit) }
        case "repeat_count": return both { "\(JSNumber.string($0))×" }
        case "step_type":
            guard case .text(let from) = change.from, case .text(let to) = change.to else { return nil }
            return "Type \(CardioPlan.stepTypeLabel(from)) → \(CardioPlan.stepTypeLabel(to))"
        case "targets":
            guard let from = targets(change.from), let to = targets(change.to) else { return nil }
            return "Targets \(from) → \(to)"
        case "notes": return "Notes changed"
        case "exercise_id": return "Exercise changed"
        default: return nil
        }
    }
}
