import Foundation

/// The fields of the goal form, in the order they are shown.
public enum GoalFormField: Hashable, Sendable {
    case name, goalType, priority, startDate, targetDate, distance, distanceKm, finishTime
    /// By its row, from 0.
    case lift(Int)
    case notes
}

/// What the form is checked against.
public struct GoalFormContext: Sendable, Equatable {
    public var weightUnit: WeightUnit
    public var distanceUnit: DistanceUnit
    /// Today in the profile's timezone.
    public var today: CalendarDate
    /// The active primary goals, current and upcoming.
    public var primaries: [PrimaryCandidate]
    /// Nil for a new goal, as are the other stored values.
    public var goalID: UUID?
    public var storedPriority: GoalPriority?
    public var storedStatus: GoalStatus?
    public var storedTargetDate: CalendarDate?

    public init(
        weightUnit: WeightUnit, distanceUnit: DistanceUnit, today: CalendarDate, primaries: [PrimaryCandidate],
        goalID: UUID? = nil, storedPriority: GoalPriority? = nil, storedStatus: GoalStatus? = nil,
        storedTargetDate: CalendarDate? = nil
    ) {
        self.weightUnit = weightUnit
        self.distanceUnit = distanceUnit
        self.today = today
        self.primaries = primaries
        self.goalID = goalID
        self.storedPriority = storedPriority
        self.storedStatus = storedStatus
        self.storedTargetDate = storedTargetDate
    }

    /// For editing the goal of a detail view.
    public init(_ view: GoalViewData) {
        self.init(
            weightUnit: view.units.weight, distanceUnit: view.units.distance, today: view.today,
            primaries: view.primaries.map { PrimaryCandidate($0) }, goalID: view.goal.id,
            storedPriority: view.goal.priority.value, storedStatus: view.goal.status.value,
            storedTargetDate: view.goal.targetDate)
    }

    /// For a new goal.
    public init(goals: GoalsViewData, weightUnit: WeightUnit, distanceUnit: DistanceUnit) {
        self.init(
            weightUnit: weightUnit, distanceUnit: distanceUnit, today: goals.today,
            primaries: goals.goals.map { PrimaryCandidate($0) }.filter(\.isActivePrimary))
    }

    /// Only an active goal can become primary.
    public var offersPrimary: Bool {
        goalID == nil || storedStatus == .active || storedPriority == .primary
    }
}

/// What the goal form holds: the web app's `goal-form.tsx` and `domain/goals/form.ts`. A stored number
/// that was not typed over is sent back as it was, so converting units never changes it.
public struct GoalForm: Sendable, Equatable {
    public struct Lift: Sendable, Equatable {
        public var name = ""
        public var weight = ""
        public var reps = ""
        var stored: StoredNumber?

        public init(name: String = "", weight: String = "", reps: String = "") {
            self.name = name
            self.weight = weight
            self.reps = reps
        }
    }

    /// A stored value and the text it was shown as.
    struct StoredNumber: Sendable, Equatable {
        let text: String
        let value: Double
    }

    public var name = ""
    public var type = GoalType.marathon
    public var priority = GoalPriority.secondary
    public var startDate: CalendarDate?
    public var targetDate: CalendarDate?
    public var distance = RaceDistance.fiveK
    /// In the user's distance unit.
    public var distanceText = ""
    public var finishTime = ""
    public var lifts: [Lift]
    public var notes = ""
    private var storedDistance: StoredNumber?

    public static let types: [GoalType] = [
        .ironman, .halfIronman, .marathon, .halfMarathon, .fiveToTenK, .cyclingEvent, .strength,
        .generalFitness, .custom,
    ]
    public static let liftRows = 5
    public static let nameLimit = 120
    public static let notesLimit = 2000
    public static let fixFields = "Please fix the highlighted fields."

    private static let maxFinishTimeS = 172_800
    private static let maxDistanceKm = 2000.0
    private static let maxLiftKg = 1000.0
    private static let maxLiftReps = 100

    public static func hasFinishTime(_ type: GoalType) -> Bool {
        switch type {
        case .ironman, .halfIronman, .marathon, .halfMarathon, .fiveToTenK, .cyclingEvent: true
        case .strength, .generalFitness, .custom: false
        }
    }

    public static func hasTargets(_ type: GoalType) -> Bool {
        type != .generalFitness && type != .custom
    }

    /// A new goal.
    public init() {
        lifts = Array(repeating: Lift(), count: Self.liftRows)
    }

    /// Nil for a goal this build cannot send back unchanged: an unknown type, priority or distance.
    public init?(_ goal: GoalViewData.Goal, weightUnit: WeightUnit, distanceUnit: DistanceUnit) {
        self.init()
        guard let type = goal.goalType.value, let priority = goal.priority.value else { return nil }
        let metrics = goal.targetMetrics
        if let race = metrics.distance {
            guard let race = race.value else { return nil }
            distance = race
        }
        name = goal.name
        self.type = type
        self.priority = priority
        startDate = goal.startDate
        targetDate = goal.targetDate
        notes = goal.notes ?? ""
        finishTime = metrics.targetFinishTimeS.map(GoalText.formatDuration) ?? ""
        if let km = metrics.distanceKm {
            distanceText = UnitFormat.goalDistanceInputValue(km, distanceUnit)
            storedDistance = StoredNumber(text: distanceText, value: km)
        }
        // More than the form's rows are all shown, so that saving drops none.
        for (index, stored) in (metrics.lifts ?? []).enumerated() {
            var lift = Lift(
                name: stored.exerciseName,
                weight: JSNumber.string(UnitFormat.fromKg(stored.weightKg, weightUnit)), reps: String(stored.reps))
            lift.stored = StoredNumber(text: lift.weight, value: stored.weightKg)
            if index < lifts.count {
                lifts[index] = lift
            } else {
                lifts.append(lift)
            }
        }
    }

    /// Why the form cannot be sent, by field; empty when it can.
    public func problems(_ context: GoalFormContext) -> GoalFormProblems {
        check(context).problems
    }

    /// Nil when there are problems.
    public func body(_ context: GoalFormContext) -> GoalBody? {
        let result = check(context)
        guard result.problems.isEmpty, let target = result.target else { return nil }
        return GoalBody(
            name: jsTrim(name), priority: priority, startDate: startDate, targetDate: targetDate,
            notes: jsTrim(notes).isEmpty ? nil : jsTrim(notes), target: target)
    }

    /// What saving as primary will do, under the Priority field. Only a preview.
    public func primaryHint(_ context: GoalFormContext) -> String {
        guard priority == .primary else { return "" }
        let result = PrimaryRules.check(
            id: context.goalID, alreadyPrimary: context.storedPriority == .primary, startDate: startDate,
            targetDate: targetDate, primaries: context.primaries, today: context.today)
        switch result {
        case .refused(_, let message):
            return message
        case .allowed(let replaces):
            if let startDate, startDate > context.today {
                let others = context.primaries.filter { context.goalID == nil || $0.id != context.goalID }
                let current = PrimaryRules.current(others, today: context.today)
                let until = current.map { " \($0.name) stays primary until then." } ?? ""
                return "Becomes your primary goal on \(GoalText.date(startDate)).\(until)"
            }
            return replaces.map {
                "Replaces \($0.name) as your primary goal now. To plan ahead instead, set a later start date."
            } ?? ""
        }
    }

    private func check(_ context: GoalFormContext) -> (problems: GoalFormProblems, target: GoalTarget?) {
        var problems = GoalFormProblems()
        if jsTrim(name).isEmpty {
            problems.add(.name, "Name is required")
        } else if jsTrim(name).utf16.count > Self.nameLimit {
            problems.add(.name, "Use at most \(Self.nameLimit) characters")
        }
        if jsTrim(notes).utf16.count > Self.notesLimit {
            problems.add(.notes, "Use at most \(Self.notesLimit) characters")
        }
        let target = target(context, &problems)
        if let startDate, let targetDate, startDate > targetDate {
            problems.set(.startDate, "Start date must be on or before the target date.")
        }
        // As the server, the dates against today and the other goals only once the rest is right.
        guard problems.isEmpty else { return (problems, nil) }
        if let targetDate, targetDate != context.storedTargetDate, targetDate < context.today {
            problems.add(.targetDate, "Target date must be today or later.")
        } else if priority == .primary {
            if !context.offersPrimary {
                problems.add(.priority, "Only an active goal can be primary. Resume it first.")
            } else if context.goalID == nil || context.storedStatus == .active,
                case .refused(let field, let message) = PrimaryRules.check(
                    id: context.goalID, alreadyPrimary: context.storedPriority == .primary,
                    startDate: startDate, targetDate: targetDate, primaries: context.primaries,
                    today: context.today)
            {
                problems.add(field, message)
            }
        }
        return (problems, target)
    }

    private func target(_ context: GoalFormContext, _ problems: inout GoalFormProblems) -> GoalTarget? {
        var time: Int?
        let typedTime = jsTrim(finishTime)
        if Self.hasFinishTime(type), !typedTime.isEmpty {
            if let seconds = GoalText.parseDuration(typedTime) {
                if seconds < 1 {
                    problems.add(.finishTime, "Finish time must be at least \(GoalText.formatDuration(1))")
                } else if seconds > Self.maxFinishTimeS {
                    problems.add(
                        .finishTime,
                        "Finish time must be at most \(GoalText.formatDuration(Self.maxFinishTimeS))")
                } else {
                    time = seconds
                }
            } else {
                problems.add(.finishTime, "Use h:mm:ss or mm:ss")
            }
        }
        switch type {
        case .ironman: return .ironman(finishTimeS: time)
        case .halfIronman: return .halfIronman(finishTimeS: time)
        case .marathon: return .marathon(finishTimeS: time)
        case .halfMarathon: return .halfMarathon(finishTimeS: time)
        case .fiveToTenK: return .fiveToTenK(distance: distance, finishTimeS: time)
        case .cyclingEvent:
            return .cyclingEvent(distanceKm: distanceKm(context.distanceUnit, &problems), finishTimeS: time)
        case .strength:
            var result: [TargetLift] = []
            for (index, lift) in lifts.enumerated() {
                if let found = Self.lift(lift, at: index, unit: context.weightUnit, &problems) {
                    result.append(found)
                }
            }
            return .strength(lifts: result.isEmpty ? nil : result)
        case .generalFitness: return .generalFitness
        case .custom: return .custom
        }
    }

    /// As a web number input: a decimal comma is a point.
    private static func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: ".")).flatMap { $0.isFinite ? $0 : nil }
    }

    private func distanceKm(_ unit: DistanceUnit, _ problems: inout GoalFormProblems) -> Double? {
        let text = jsTrim(distanceText)
        if text.isEmpty { return nil }
        if let storedDistance, storedDistance.text == text { return storedDistance.value }
        guard let typed = Self.number(text) else {
            problems.add(.distanceKm, "Enter the distance as a number")
            return nil
        }
        let km = UnitFormat.goalDistanceToKm(typed, unit)
        if typed <= 0 || km <= 0 {
            problems.add(.distanceKm, "Distance must be more than 0")
        } else if km > Self.maxDistanceKm {
            let limit = JSNumber.grouped(UnitFormat.maxGoalDistance(Self.maxDistanceKm, unit))
            problems.add(.distanceKm, "Distance must be at most \(limit) \(unit.rawValue)")
        } else {
            return km
        }
        return nil
    }

    /// Nil for a blank row and for one with problems.
    private static func lift(
        _ row: Lift, at index: Int, unit: WeightUnit, _ problems: inout GoalFormProblems
    ) -> TargetLift? {
        let name = jsTrim(row.name)
        let weight = jsTrim(row.weight)
        let repsText = jsTrim(row.reps)
        if name.isEmpty, weight.isEmpty, repsText.isEmpty { return nil }
        let number = index + 1
        let label = name.isEmpty ? "Lift \(number)" : "Lift \(number) (\(name))"
        var isValid = true
        func bad(_ message: String) {
            problems.add(.lift(index), message)
            isValid = false
        }
        if name.isEmpty {
            bad("Lift \(number): enter the exercise name")
        } else if name.utf16.count > nameLimit {
            bad("Lift \(number): check the exercise name")
        }

        var kg = 0.0
        if weight.isEmpty {
            bad("\(label): enter a weight")
        } else if let stored = row.stored, stored.text == weight {
            kg = stored.value
        } else if let typed = Self.number(weight) {
            kg = UnitFormat.toKg(typed, unit)
            if kg <= 0 {
                bad("\(label): weight must be more than 0")
            } else if kg > maxLiftKg {
                let limit = JSNumber.grouped(UnitFormat.fromKg(maxLiftKg, unit).rounded(.down))
                bad("\(label): weight must be at most \(limit) \(unit.rawValue)")
            }
        } else {
            bad("\(label): weight must be a number")
        }

        var reps = 0
        if repsText.isEmpty {
            bad("\(label): enter the reps")
        } else if let typed = Self.number(repsText) {
            if typed != typed.rounded() || typed < 1 || typed > Double(maxLiftReps) {
                bad("\(label): reps must be between 1 and \(maxLiftReps)")
            } else {
                reps = Int(typed)
            }
        } else {
            bad("\(label): reps must be a number")
        }
        return isValid ? TargetLift(exerciseName: name, weightKg: kg, reps: reps) : nil
    }
}

/// The messages under the fields.
public struct GoalFormProblems: Sendable, Equatable {
    public private(set) var fields: [GoalFormField: [String]] = [:]

    public init() {}

    public var isEmpty: Bool { fields.isEmpty }

    public subscript(_ field: GoalFormField) -> [String] { fields[field] ?? [] }

    /// The first message of a field.
    public func first(_ field: GoalFormField) -> String? { fields[field]?.first }

    mutating func add(_ field: GoalFormField, _ message: String) {
        fields[field, default: []].append(message)
    }

    mutating func set(_ field: GoalFormField, _ message: String) {
        fields[field] = [message]
    }

    /// Drops the messages of what was typed in since.
    public mutating func clear(from old: GoalForm, to new: GoalForm) {
        if old.name != new.name { fields[.name] = nil }
        if old.type != new.type { fields[.goalType] = nil }
        if old.priority != new.priority { fields[.priority] = nil }
        if old.startDate != new.startDate { fields[.startDate] = nil }
        if old.targetDate != new.targetDate { fields[.targetDate] = nil }
        if old.distance != new.distance { fields[.distance] = nil }
        if old.distanceText != new.distanceText { fields[.distanceKm] = nil }
        if old.finishTime != new.finishTime { fields[.finishTime] = nil }
        if old.notes != new.notes { fields[.notes] = nil }
        for (index, lift) in new.lifts.enumerated() where index >= old.lifts.count || old.lifts[index] != lift {
            fields[.lift(index)] = nil
        }
    }
}

/// The add and edit form of a milestone.
public struct MilestoneForm: Sendable, Equatable {
    public enum Field: Hashable, Sendable {
        case name, date, notes
    }

    public var name = ""
    public var date: CalendarDate
    public var kind = MilestoneKind.milestone
    public var notes = ""

    public static let kinds: [MilestoneKind] = [.milestone, .event, .race]

    /// A new one starts today, or on the goal's date once that has passed.
    public init(today: CalendarDate, goalTargetDate: CalendarDate?) {
        date = goalTargetDate.map { min($0, today) } ?? today
    }

    /// Nil for a kind this build cannot send back.
    public init?(_ milestone: GoalViewData.Milestone) {
        guard let kind = milestone.kind.value else { return nil }
        name = milestone.name
        date = milestone.date
        self.kind = kind
        notes = milestone.notes ?? ""
    }

    public func problems(goalTargetDate: CalendarDate?) -> [Field: String] {
        var problems: [Field: String] = [:]
        if jsTrim(name).isEmpty {
            problems[.name] = "Name is required"
        } else if jsTrim(name).utf16.count > GoalForm.nameLimit {
            problems[.name] = "Use at most \(GoalForm.nameLimit) characters"
        }
        if jsTrim(notes).utf16.count > GoalForm.notesLimit {
            problems[.notes] = "Use at most \(GoalForm.notesLimit) characters"
        }
        if let goalTargetDate, date > goalTargetDate {
            problems[.date] =
                "Milestone date must be on or before the goal date (\(GoalText.date(goalTargetDate)))."
        }
        return problems
    }

    public func body(goalTargetDate: CalendarDate?) -> MilestoneBody? {
        guard problems(goalTargetDate: goalTargetDate).isEmpty else { return nil }
        let notes = jsTrim(notes)
        return MilestoneBody(name: jsTrim(name), date: date, kind: kind, notes: notes.isEmpty ? nil : notes)
    }
}
