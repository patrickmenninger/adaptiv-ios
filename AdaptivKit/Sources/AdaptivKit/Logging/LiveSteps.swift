import Foundation

// Port of `domain/sessions/live-steps.ts` and `step-label.ts`: which steps the "Steps" list shows, the
// progress of each chart bar and the wording of a step. No value is invented.

public struct StepWindow: Sendable, Equatable {
    /// Steps done before the first listed done row.
    public let earlier: Int
    /// The most recent done steps, oldest first.
    public let done: [Int]
    public let current: Int
    public let next: [Int]
    /// Steps after the listed next ones.
    public let more: Int
    public let doneCount: Int
}

public enum StepState: Sendable, Equatable {
    case done, current, todo
}

/// The big figure of the NOW block, and the current row's right side.
public struct StepClock: Sendable, Equatable {
    public let text: String
    public let caption: String
    /// What VoiceOver calls the figure.
    public let label: String
    public let row: String
    public let isOver: Bool

    public init(durationS: Int?, since: Date?, now: Date) {
        guard let since else {
            text = "—"
            caption = "Tap Start step"
            label = durationS == nil ? "Time in step" : "Time left in step"
            row = "Not started"
            isOver = false
            return
        }
        let inStep = max(0, Int(now.timeIntervalSince(since).rounded(.down)))
        guard let durationS else {
            text = SessionClock.clock(inStep)
            caption = "In step"
            label = "Time in step"
            row = "\(SessionClock.clock(inStep)) in step"
            isOver = false
            return
        }
        let left = durationS - inStep
        isOver = left < 0
        let figure = SessionClock.clock(abs(left))
        text = isOver ? "+\(figure)" : figure
        caption = isOver ? "Over" : "Left"
        label = isOver ? "Over step time" : "Time left in step"
        row = isOver ? "+\(figure) over" : "\(figure) left"
    }
}

public enum LiveSteps {
    /// "Active 2", or the exercise: a step within a repeat is told apart by its round.
    public static func shortName(_ step: Interval) -> String {
        let name = step.movement ?? CardioPlan.stepTitle(step.stepType)
        return rep(step).map { "\(name) \($0.round)" } ?? name
    }

    /// "10 min", "45 sec", "800 m"; "" with neither.
    public static func shortLength(_ step: Interval, unit: DistanceUnit, sport: String?) -> String {
        if let seconds = step.durationS { return WorkoutShape.length(Double(seconds)) }
        return step.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, unit) } ?? ""
    }

    /// "10 min, 4:50–5:00".
    public static func shortDetail(
        _ step: Interval, unit: DistanceUnit, paceUnit: PaceUnit, sport: String?
    ) -> String {
        ([shortLength(step, unit: unit, sport: sport)] + step.targets.prefix(1).map {
            let target = StepItem.target($0, paceUnit: paceUnit)
            return $0.metric == .powerW ? "\(target.value) W" : [target.value, target.unit].compactMap { $0 }.joined(separator: " ")
        }).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// "Cool-down 5:00", "Run 800 m": how the list names the last step it does not show.
    public static func lastLabel(_ step: Interval, sport: String?, unit: DistanceUnit) -> String {
        let title = title(step, sport: sport, unit: unit)
        let amount = isWork(step) ? "" : amount(step, unit: unit, sport: sport)
        return amount.isEmpty ? title : "\(title) \(amount)"
    }

    /// Up to `maxDone` done, the current, the next `nextCount`, then a count of the rest; nil with no steps.
    public static func window(total: Int, index: Int, maxDone: Int = 3, nextCount: Int = 2) -> StepWindow? {
        guard total > 0 else { return nil }
        let current = max(0, min(index, total - 1))
        let firstDone = max(0, current - maxDone)
        let next = (0..<min(nextCount, total - 1 - current)).map { current + 1 + $0 }
        return StepWindow(
            earlier: firstDone, done: Array(firstDone..<current), current: current, next: next,
            more: total - 1 - current - next.count, doneCount: current)
    }

    public static func states(total: Int, index: Int) -> [StepState] {
        let current = max(0, min(index, total - 1))
        return (0..<max(0, total)).map { $0 < current ? .done : $0 == current ? .current : .todo }
    }

    /// The round of the repeat, counted from 1; nil outside a repeat.
    public static func rep(_ step: Interval?) -> (round: Int, rounds: Int)? {
        guard let step, let round = step.round, let rounds = step.rounds else { return nil }
        return (round, rounds)
    }

    /// "Step 2 / 8 · round 1/3".
    public static func place(_ intervals: [Interval], index: Int) -> String {
        let step = intervals.indices.contains(index) ? intervals[index] : nil
        let round = rep(step).map { " · round \($0.round)/\($0.rounds)" } ?? ""
        return "Step \(index + 1) / \(intervals.count)\(round)"
    }

    private static func isWork(_ step: Interval) -> Bool { step.stepType == "active" }

    /// The step's type as a label: "Warm-up", "Recovery".
    public static func name(_ step: Interval) -> String { CardioPlan.stepTypeLabel(step.stepType) }

    /// The step's time and/or distance; "" when it has neither.
    public static func amount(_ step: Interval, unit: DistanceUnit = .km, sport: String? = nil) -> String {
        CardioPlan.amount(durationS: step.durationS, distanceM: step.distanceM, distanceUnit: unit, sport: sport)
    }

    /// "Run 800 m", "Recover", "Warm-up"; an exercise named on the step wins.
    public static func title(_ step: Interval, sport: String?, unit: DistanceUnit) -> String {
        if let movement = step.movement { return movement }
        if step.stepType == "recovery" { return "Recover" }
        if !isWork(step) { return name(step) }
        let amount =
            if let metres = step.distanceM {
                UnitFormat.formatSportDistance(metres, sport: sport, unit)
            } else {
                step.durationS.map { DurationText.format(seconds: Double($0)) } ?? ""
            }
        let verbs = ["run": "Run", "bike": "Ride", "swim": "Swim"]
        return [sport.flatMap { verbs[$0] } ?? "Active", amount].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "Interval" for an active step inside a repeat, else its type label.
    public static func kindLabel(_ step: Interval) -> String {
        if isWork(step) { return step.rounds != nil ? "Interval" : "Active" }
        return name(step)
    }

    /// The line under the big name.
    public static func subline(_ step: Interval, unit: DistanceUnit, sport: String? = nil) -> String {
        if isWork(step) || step.movement != nil {
            let amount = step.movement != nil && !isWork(step) ? amount(step, unit: unit, sport: sport) : ""
            return [kindLabel(step), amount].filter { !$0.isEmpty }.joined(separator: " · ")
        }
        let amount = amount(step, unit: unit, sport: sport)
        return amount.isEmpty ? kindLabel(step) : amount
    }

    /// The list row's name: the title, and "· rep n" on an active step inside a repeat.
    public static func rowName(_ step: Interval, sport: String?, unit: DistanceUnit) -> String {
        let title = title(step, sport: sport, unit: unit)
        guard isWork(step), let round = step.round else { return title }
        return "\(title) · rep \(round)"
    }

    /// "3:00–3:10/km", "zone 2", else "Power 200–220 W".
    public static func compactTarget(_ target: PlanTarget, paceUnit: PaceUnit) -> String {
        func range(_ text: (Double) -> String) -> String {
            target.low == target.high ? text(target.low) : "\(text(target.low))–\(text(target.high))"
        }
        switch target.metric {
        case .paceSPerKm: return "\(range { UnitFormat.paceToInput($0, paceUnit) })/\(paceUnit.rawValue)"
        case .hrZone: return "zone \(range { JSNumber.string($0) })"
        default: return CardioPlan.targetLine(target, paceUnit: paceUnit)
        }
    }

    /// "HR Zone: 2–3", "Power: 200–220 W".
    public static func formatTarget(_ target: PlanTarget, paceUnit: PaceUnit) -> String {
        let line = CardioPlan.targetLine(target, paceUnit: paceUnit)
        let label =
            switch target.metric {
            case .hrZone: "HR Zone"
            case .hrBpm: "Heart rate"
            case .powerW: "Power"
            case .cadenceRpm: "Cadence"
            case .paceSPerKm: "Pace"
            case .rpe: "RPE"
            }
        return "\(label):\(line.dropFirst(label.count))"
    }

    /// The list row's right side: an active step's targets; any other step's amount, then its targets.
    public static func rowDetail(
        _ step: Interval, unit: DistanceUnit, paceUnit: PaceUnit, sport: String? = nil
    ) -> String {
        let targets = step.targets.map { compactTarget($0, paceUnit: paceUnit) }
        let parts = isWork(step) ? targets : [amount(step, unit: unit, sport: sport)] + targets
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension SessionLog {
    /// What is left of the steps; nil when some have no time of their own.
    public func stepSecondsLeft(now: Date) -> Int? {
        let intervals = intervals
        let index = currentStepIndex
        guard intervals.indices.contains(index), let current = intervals[index].durationS else { return nil }
        let coming = intervals.dropFirst(index + 1).map(\.durationS)
        guard !coming.contains(nil) else { return nil }
        let inStep = tracker.map { max(0, Int(now.timeIntervalSince($0.since.date))) } ?? 0
        return max(0, current - inStep) + coming.compactMap { $0 }.reduce(0, +)
    }

    /// What is going on, for the small bar: "Rest 1:12", or "Active 2, 6:24 left". Nil when nothing is timed.
    public func nowLine(at now: Date) -> String? {
        if isPaused { return "Paused" }
        if let timer = restTimer, timer.endsAt > now {
            return "Rest \(Rest.clock(Rest.secondsLeft(timer, now: now)))"
        }
        let intervals = intervals
        guard let tracker, intervals.indices.contains(currentStepIndex) else { return nil }
        let step = intervals[currentStepIndex]
        let clock = StepClock(durationS: step.durationS, since: tracker.since.date, now: now)
        return "\(LiveSteps.shortName(step)), \(clock.row)"
    }
}
