import Foundation

// The rows of a running cardio session: the plan's steps, or the session's own after edits. Port of
// `sessionStepsFromPlan` and `sessionStepRows` (`domain/sessions/step-edits.ts`).

/// A flat step as the tracker reads it. An added step's id is its draft key.
public struct SessionStepRow: Sendable, Equatable, Codable, Identifiable {
    public var id: String
    public var parentStepId: String?
    /// Order among siblings.
    public var position: Int
    public var stepType: ServerValue<StepType>
    public var repeatCount: Int?
    public var durationS: Int?
    public var distanceM: Double?
    public var targets: [CardioTarget]
    public var notes: String?
    public var exerciseId: UUID?

    public init(
        id: String, parentStepId: String? = nil, position: Int, stepType: ServerValue<StepType>,
        repeatCount: Int? = nil, durationS: Int? = nil, distanceM: Double? = nil, targets: [CardioTarget] = [],
        notes: String? = nil, exerciseId: UUID? = nil
    ) {
        self.id = id
        self.parentStepId = parentStepId
        self.position = position
        self.stepType = stepType
        self.repeatCount = repeatCount
        self.durationS = durationS
        self.distanceM = distanceM
        self.targets = targets
        self.notes = notes
        self.exerciseId = exerciseId
    }

    public init(_ step: CardioStep) {
        self.init(
            id: step.id.wire, parentStepId: step.parentStepId?.wire, position: step.position,
            stepType: step.stepType, repeatCount: step.repeatCount, durationS: step.durationS,
            distanceM: step.distanceM, targets: step.targets, notes: step.notes, exerciseId: step.exerciseId)
    }

    /// The row as Finish sends it; nil for a step type this build does not know.
    public var finishStep: FinishStep? {
        guard let type = stepType.value else { return nil }
        return FinishStep(
            id: id, parentStepId: parentStepId, position: position, stepType: type, repeatCount: repeatCount,
            durationS: durationS, distanceM: distanceM, targets: targets, notes: notes, exerciseId: exerciseId)
    }
}

/// Why edited steps cannot be used, one line each: "Step 2.1: ...".
public struct StepProblems: Error, Sendable, Equatable {
    public let lines: [String]
}

extension DraftStep {
    /// The id its row and interval keys use: the planned step's, or the key of an added one.
    public var stepId: String { rowId?.wire ?? key.wire }
}

public enum SessionSteps {
    public static func sport(_ raw: String?) -> Sport {
        raw.flatMap(Sport.init(rawValue:)) ?? .other
    }

    /// The session's starting copy: the planned rows as typed text.
    public static func fromPlan(_ rows: [SessionStepRow], sport: String?, units: Units) -> [DraftStep] {
        CardioDraft.steps(from: rows, sport: self.sport(sport), units: units)
    }

    private static func draft(_ steps: [DraftStep], sport: String?) -> CardioDraft {
        CardioDraft(
            details: PlanDetails(title: "session", date: .epoch),
            sport: self.sport(sport), steps: steps)
    }

    /// "Step 2, step 1: ..." as the session editor writes it: "Step 2.1: ...".
    private static func sessionLine(_ line: String) -> String {
        guard let colon = line.firstIndex(of: ":") else { return line }
        let place = line[..<colon].replacingOccurrences(of: ", step ", with: ".")
        return place + line[colon...]
    }

    /// The edited steps as rows, checked by the builder's own rules. Positions follow the order; a repeat's
    /// steps have its id as parent. An untouched value is the plan's exact one.
    public static func rows(_ steps: [DraftStep], sport: String?, units: Units) throws(StepProblems)
        -> [SessionStepRow]
    {
        let draft = draft(steps, sport: sport)
        let checked: [InputStep]
        do throws(PlanProblems) {
            let workout = try draft.workout(units: units, names: [:]).workout
            guard case .cardio(_, let list) = workout.content else {
                throw PlanProblems(lines: ["Steps: these steps cannot be read"])
            }
            checked = list
        } catch {
            throw StepProblems(lines: error.lines.map(sessionLine))
        }

        var rows: [SessionStepRow] = []
        func row(_ step: DraftStep, _ input: InputStep, parent: String?, position: Int) -> SessionStepRow {
            SessionStepRow(
                id: step.stepId, parentStepId: parent, position: position, stepType: input.stepType,
                repeatCount: input.repeatCount, durationS: input.durationS, distanceM: input.distanceM,
                targets: input.targets, notes: input.notes, exerciseId: input.exerciseId)
        }
        for (index, (step, input)) in zip(steps, checked).enumerated() {
            let top = row(step, input, parent: nil, position: index)
            rows.append(top)
            for (place, (child, inner)) in zip(step.children, input.children).enumerated() {
                rows.append(row(child, inner, parent: top.id, position: place))
            }
        }
        return rows
    }

    /// Keys of the steps that are read only because they are done: a step before the current one, a
    /// repeat's step whose rounds are all before it, and a repeat once all of its steps are locked.
    public static func lockedKeys(_ steps: [DraftStep], intervals: [Interval], currentIndex: Int) -> Set<UUID> {
        let done = Set(intervals.prefix(max(0, currentIndex)).map(\.key))
        var locked: Set<UUID> = []
        for step in steps {
            guard step.isRepeat else {
                if done.contains(step.stepId) { locked.insert(step.key) }
                continue
            }
            let childLocked = step.children.map { child in
                let prefix = "\(child.stepId):"
                let keys = intervals.map(\.key).filter { $0.hasPrefix(prefix) }
                return !keys.isEmpty && keys.allSatisfy(done.contains)
            }
            for (child, isLocked) in zip(step.children, childLocked) where isLocked { locked.insert(child.key) }
            if !childLocked.isEmpty, childLocked.allSatisfy({ $0 }) { locked.insert(step.key) }
        }
        return locked
    }

    /// The edit with the done steps as they were before it. They stay first, and so does the repeat being
    /// done, with its done steps first; without newly done steps the edit comes back unchanged.
    public static func keepingDone(_ after: [DraftStep], before: [DraftStep], locked: Set<UUID>) -> [DraftStep] {
        let done = before.filter { locked.contains($0.key) }
        var open = after.filter { !locked.contains($0.key) }
        if let was = before.first(where: { step in
            !locked.contains(step.key) && step.children.contains { locked.contains($0.key) }
        }) {
            var repeated = open.first { $0.key == was.key } ?? was
            repeated.children =
                was.children.filter { locked.contains($0.key) }
                + repeated.children.filter { !locked.contains($0.key) }
            open.removeAll { $0.key == was.key }
            open.insert(repeated, at: 0)
        }
        return done + open
    }

    /// The current interval after an edit: the same one by key, else the first that came after it or is
    /// new, else the end of the list.
    public static func remapCurrent(_ old: [Interval], _ new: [Interval], currentIndex: Int) -> Int {
        let current = old.indices.contains(currentIndex) ? old[currentIndex] : nil
        let oldKeys = Dictionary(
            old.enumerated().map { ($0.element.key, $0.offset) }, uniquingKeysWith: { _, last in last })
        if let current, let same = new.firstIndex(where: { $0.key == current.key }) { return same }
        let next = new.firstIndex { interval in
            guard let was = oldKeys[interval.key] else { return true }
            return was > currentIndex
        }
        return next ?? new.count
    }

    /// Done must refuse a repeat count lower than the round the athlete is on.
    public static func repeatCountError(_ after: [DraftStep], intervals: [Interval], currentIndex: Int) -> String? {
        guard intervals.indices.contains(currentIndex) else { return nil }
        let current = intervals[currentIndex]
        guard let round = current.round, let colon = current.key.lastIndex(of: ":") else { return nil }
        let childId = String(current.key[..<colon])
        guard
            let repeated = after.first(where: { step in
                step.isRepeat && step.children.contains { $0.stepId == childId }
            }),
            !jsTrim(repeated.repeatCount).isEmpty,
            case .number(let count) = PlanNumber.parse(repeated.repeatCount),
            count == count.rounded(), count < Double(round)
        else { return nil }
        return "Repeat count can't be lower than the round you're on (\(round))."
    }
}
