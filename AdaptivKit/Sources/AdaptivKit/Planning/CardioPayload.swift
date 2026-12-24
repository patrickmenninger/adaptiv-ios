import Foundation

/// The cardio draft as it would be saved, before it is checked: the web builder's payload.
public struct CardioPayload: Sendable, Equatable {
    public struct Target: Sendable, Equatable {
        public var metric: ServerValue<TargetMetric>
        public var low: PlanNumber
        public var high: PlanNumber
    }

    public struct Step: Sendable, Equatable {
        public var id: UUID?
        public var stepType: ServerValue<StepType>
        public var repeatCount: PlanNumber
        public var durationS: PlanNumber
        public var distanceM: PlanNumber
        public var targets: [Target]
        public var notes: String?
        public var exerciseId: UUID?
        public var children: [Step]
    }

    public var title: String
    public var date: CalendarDate
    public var time: String?
    public var goalId: UUID?
    public var phaseId: UUID?
    public var durationS: PlanNumber
    public var instructions: String?
    public var sport: Sport
    public var steps: [Step]
}

extension PlanNumber {
    /// A typed time or pace as the number it means.
    init(_ parsed: ParsedDuration) {
        switch parsed {
        case .empty: self = .none
        case .seconds(let value): self = .number(value)
        case .raw(let text): self = .raw(text)
        }
    }
}

extension CardioDraft {
    public func payload(units: Units) -> CardioPayload {
        CardioPayload(
            title: details.title, date: details.date, time: details.time.isEmpty ? nil : details.time,
            goalId: details.goalId, phaseId: details.phaseId, durationS: details.durationSeconds,
            instructions: PlanDetails.text(details.instructions), sport: sport,
            steps: steps.map { payload($0, units: units, isChild: false) })
    }

    func payload(_ step: DraftStep, units: Units, isChild: Bool) -> CardioPayload.Step {
        let isRepeat = step.isRepeat
        return CardioPayload.Step(
            id: step.rowId, stepType: step.stepType,
            repeatCount: isRepeat ? .parse(step.repeatCount) : .none,
            durationS: isRepeat ? .none : PlanNumber(DurationText.parse(step.duration)),
            distanceM: isRepeat ? .none : metres(step, units: units),
            targets: step.targets.map { target in
                CardioPayload.Target(
                    metric: target.metric,
                    low: number(target.low, loaded: target.loadedLow, isPace: target.isPace, units: units),
                    high: number(target.high, loaded: target.loadedHigh, isPace: target.isPace, units: units))
            },
            notes: PlanDetails.text(step.notes),
            // Movements exist only on steps of "other" workouts; another sport drops them.
            exerciseId: sport == .other && !isRepeat ? step.exerciseId : nil,
            children: isRepeat && !isChild ? step.children.map { payload($0, units: units, isChild: true) } : [])
    }

    /// The typed distance in metres.
    func metres(_ step: DraftStep, units: Units) -> PlanNumber {
        if let loaded = step.loadedDistance, loaded.display == jsTrim(step.distance) {
            return .number(loaded.stored)
        }
        let typed = PlanNumber.parse(step.distance)
        if case .number(let value) = typed {
            return .number(UnitFormat.toMetres(value, Self.distanceUnit(sport, units.distance)))
        }
        return typed
    }

    /// A typed target value; pace as seconds per km.
    func number(_ text: String, loaded: LoadedValue?, isPace: Bool, units: Units) -> PlanNumber {
        guard isPace else { return .parse(text) }
        if let loaded, loaded.display == jsTrim(text) { return .number(loaded.stored) }
        return PlanNumber(UnitFormat.parsePace(text, units.pace.forSport(sport.rawValue)))
    }

    /// The workout to send, or what to fix: the server's rules (`domain/plan/schema.ts`) in the words
    /// of `plan-issues.ts`. The server checks again.
    public func workout(units: Units, names: [UUID: String]) throws(PlanProblems) -> ScheduledWorkout {
        let payload = payload(units: units)
        var problems = PlanProblems()

        var time: InputTime?
        if let text = payload.time {
            time = InputTime(text)
            if time == nil { problems.add("Enter a valid time.") }
        }
        let title = jsTrim(payload.title)
        if title.isEmpty || title.utf16.count > PlanDetails.titleLimit {
            let line = title.isEmpty ? "Enter a title." : "Title must be 120 characters or fewer."
            problems.title = line
            problems.add(line)
        }
        if let text = payload.instructions, jsTrim(text).utf16.count > PlanDetails.instructionsLimit {
            let line = "Instructions must be 4,000 characters or fewer."
            problems.instructions = line
            problems.add(line)
        }
        var duration: Int?
        switch payload.durationS {
        case .none: break
        case .number(let value) where value == value.rounded() && value >= 1 && value <= 86_400:
            duration = Int(value)
        default: problems.add("Planned duration must be between 1 second and 24 hours.")
        }

        let steps = payload.steps.enumerated().map { index, step in
            Self.checked(step, at: "Step \(index + 1)", into: &problems).step
        }
        if steps.count > Self.maxSteps {
            problems.add("A workout can have at most \(Self.maxSteps) steps.")
        }

        guard problems.isEmpty else { throw problems }
        return ScheduledWorkout(
            workout: WorkoutDraft(
                title: payload.title, instructions: payload.instructions, plannedDurationS: duration,
                content: .cardio(sport: .known(payload.sport), steps: steps)),
            scheduledDate: payload.date, scheduledTime: time, goalId: payload.goalId, phaseId: payload.phaseId)
    }

    private static let paceRange = 120.0...3000.0

    private static func range(_ metric: TargetMetric) -> ClosedRange<Double> {
        switch metric {
        case .hrZone: 1...5
        case .hrBpm: 30...230
        case .powerW: 0...2500
        case .cadenceRpm: 0...250
        case .paceSPerKm: paceRange
        case .rpe: 1...10
        }
    }

    private static func outOfRange(_ metric: TargetMetric) -> String {
        let range = range(metric)
        if metric == .paceSPerKm {
            return "Pace must be between \(DurationText.format(seconds: range.lowerBound)) and "
                + "\(DurationText.format(seconds: range.upperBound)) per km"
        }
        let label =
            switch metric {
            case .hrZone: "Heart rate zone"
            case .hrBpm: "Heart rate"
            case .powerW: "Power"
            case .cadenceRpm: "Cadence"
            case .paceSPerKm: "Pace"
            case .rpe: "RPE"
            }
        return "\(label) must be between \(JSNumber.string(range.lowerBound)) and \(JSNumber.string(range.upperBound))"
    }

    /// One step as it is sent. The order of the checks is the order of the server's schema.
    private static func checked(
        _ step: CardioPayload.Step, at place: String, into problems: inout PlanProblems
    ) -> (step: InputStep, isUnreadable: Bool) {
        let isRepeat = step.stepType.value == .repeat
        // As the server: its rules about a step as a whole are not reached when a value in the step or
        // in one of its children is no number (or, for a target, missing).
        var isUnreadable = false

        var rounds: Int?
        switch step.repeatCount {
        case .none: break
        case .number(let value) where value == value.rounded():
            if value >= 1 && value <= Double(maxRounds) {
                rounds = Int(value)
            } else {
                problems.add("\(place): repeat count must be a whole number from 1 to 100")
            }
        default:
            isUnreadable = true
            problems.add("\(place): repeat count must be a whole number from 1 to 100")
        }

        var seconds: Int?
        switch step.durationS {
        case .none: break
        case .number(let value) where value >= 1 && value <= 86_400: seconds = Int(value)
        case .number: problems.add("\(place): duration must be between 1 second and 24 hours")
        case .raw:
            isUnreadable = true
            problems.add("\(place): duration must be between 1 second and 24 hours")
        }

        var metres: Double?
        switch step.distanceM {
        case .none: break
        case .number(let value) where value > 0: metres = value
        case .number: problems.add("\(place): distance must be more than 0")
        case .raw:
            isUnreadable = true
            problems.add("\(place): distance must be more than 0")
        }

        var targets: [CardioTarget] = []
        for (index, target) in step.targets.enumerated() {
            let prefix = "\(place), target \(index + 1)"
            guard let low = target.low.value, let high = target.high.value else {
                isUnreadable = true
                problems.add("\(prefix): enter a number")
                continue
            }
            if let metric = target.metric.value {
                if low > high { problems.add("\(prefix): the low value must not exceed the high value") }
                if !range(metric).contains(low) || !range(metric).contains(high) {
                    problems.add("\(prefix): \(outOfRange(metric))")
                }
            }
            targets.append(CardioTarget(metric: target.metric, low: low, high: high))
        }
        if step.targets.count > maxTargets { problems.add("\(place): at most \(maxTargets) targets") }

        if let text = step.notes, jsTrim(text).utf16.count > DraftStep.notesLimit {
            problems.add("\(place): notes must be 1,000 characters or fewer")
        }

        let children = step.children.enumerated().map { index, child in
            let result = checked(child, at: "\(place), step \(index + 1)", into: &problems)
            if result.isUnreadable { isUnreadable = true }
            return result.step
        }
        if children.count > maxChildren {
            problems.add("\(place): a repeat can have at most \(maxChildren) steps")
        }

        if isRepeat && !isUnreadable {
            if step.repeatCount == .none { problems.add("\(place): A repeat needs a repeat count") }
            if step.children.isEmpty { problems.add("\(place): A repeat needs at least one step") }
        }

        let input = InputStep(
            id: step.id, stepType: step.stepType, repeatCount: rounds, durationS: seconds, distanceM: metres,
            targets: targets, notes: step.notes, exerciseId: step.exerciseId, children: children)
        return (input, isUnreadable)
    }
}

extension CardioDraft: BuilderDraft {
    public func template(units: Units, names: [UUID: String]) throws(PlanProblems) -> WorkoutDraft {
        let draft = try workout(units: units, names: names).workout
        // As the web app's general workouts: the step total counts too. The server adds it up.
        if case .cardio(_, let steps) = draft.content, draft.plannedDurationS == nil,
            (PlanSaves.total(steps) ?? 0) > 86_400
        {
            throw PlanProblems(lines: ["Total duration must not exceed 24 hours"])
        }
        return draft
    }

    public var emptied: CardioDraft {
        var draft = self
        draft.steps = []
        draft.details.durationMinutes = ""
        draft.details.loadedDuration = nil
        return draft
    }
}
