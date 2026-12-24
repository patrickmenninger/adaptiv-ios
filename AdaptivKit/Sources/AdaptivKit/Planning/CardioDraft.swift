import Foundation

// Port of `domain/plan/cardio-builder.ts`: the cardio builder's form, where every number is the text
// that was typed. Stored values are metric; distances and paces are typed in the profile's units.

public struct DraftTarget: Sendable, Equatable, Identifiable, Codable {
    /// Only for the screen; not sent.
    public var key: UUID
    public var metric: ServerValue<TargetMetric>
    /// Pace is "m:ss" per the pace unit, everything else a plain number.
    public var low: String
    public var high: String
    public var loadedLow: LoadedValue?
    public var loadedHigh: LoadedValue?

    public var id: UUID { key }

    public init(
        key: UUID = UUID(), metric: ServerValue<TargetMetric> = .known(.hrZone), low: String = "",
        high: String = "", loadedLow: LoadedValue? = nil, loadedHigh: LoadedValue? = nil
    ) {
        self.key = key
        self.metric = metric
        self.low = low
        self.high = high
        self.loadedLow = loadedLow
        self.loadedHigh = loadedHigh
    }

    public var isPace: Bool { metric.value == .paceSPerKm }

    /// Pace is typed as m:ss and the others as plain numbers, so crossing that line clears the values.
    public mutating func setMetric(_ new: TargetMetric) {
        if isPace != (new == .paceSPerKm) {
            low = ""
            high = ""
            loadedLow = nil
            loadedHigh = nil
        }
        metric = .known(new)
    }

    /// The label of the metric in the list to choose from; the pace one names the user's unit.
    public static func label(_ metric: TargetMetric, pace: PaceUnit) -> String {
        switch metric {
        case .hrZone: "HR Zone (1-5)"
        case .hrBpm: "Heart rate (bpm)"
        case .powerW: "Power (W)"
        case .cadenceRpm: "Cadence (rpm)"
        case .paceSPerKm: "Pace (m:ss /\(pace.rawValue))"
        case .rpe: "RPE (1-10)"
        }
    }
}

public struct DraftStep: Sendable, Equatable, Identifiable, Codable {
    public var key: UUID
    /// The stored row; nil for a new one.
    public var rowId: UUID?
    public var stepType: ServerValue<StepType>
    public var repeatCount: String
    /// "m:ss" or "h:mm:ss".
    public var duration: String
    /// In metres for a swim, else in the distance unit.
    public var distance: String
    public var notes: String
    /// A movement, only in "other" workouts.
    public var exerciseId: UUID?
    public var targets: [DraftTarget]
    /// Only of a repeat.
    public var children: [DraftStep]
    /// The stored metres behind an untouched distance.
    public var loadedDistance: LoadedValue?

    public var id: UUID { key }
    public var isRepeat: Bool { stepType.value == .repeat }

    public static let notesLimit = 1000

    public init(
        key: UUID = UUID(), rowId: UUID? = nil, stepType: ServerValue<StepType> = .known(.active),
        repeatCount: String = "", duration: String = "", distance: String = "", notes: String = "",
        exerciseId: UUID? = nil, targets: [DraftTarget] = [], children: [DraftStep] = [],
        loadedDistance: LoadedValue? = nil
    ) {
        self.key = key
        self.rowId = rowId
        self.stepType = stepType
        self.repeatCount = repeatCount
        self.duration = duration
        self.distance = distance
        self.notes = notes
        self.exerciseId = exerciseId
        self.targets = targets
        self.children = children
        self.loadedDistance = loadedDistance
    }

    /// A step as added by a button: a repeat starts with two rounds.
    public static func blank(_ type: StepType = .active) -> DraftStep {
        DraftStep(stepType: .known(type), repeatCount: type == .repeat ? "2" : "")
    }

    /// The "-" and "+" of a repeat's count, kept within 1 to 100.
    public mutating func changeRounds(by delta: Int) {
        let digits = jsTrim(repeatCount).prefix { $0.isASCII && $0.isNumber }
        let current = Int(digits) ?? 0
        repeatCount = String(min(CardioDraft.maxRounds, max(1, current + delta)))
    }
}

public struct CardioDraft: Sendable, Equatable {
    public static let maxSteps = 50
    public static let maxChildren = 20
    public static let maxTargets = 6
    public static let maxRounds = 100

    public var details: PlanDetails
    /// Change it with `setSport`, which keeps the lengths of the steps.
    public private(set) var sport: Sport
    public var steps: [DraftStep]

    public init(details: PlanDetails, sport: Sport, steps: [DraftStep] = []) {
        self.details = details
        self.sport = sport
        self.steps = steps
    }

    /// A new workout: the title is the sport's name and nothing else is filled in.
    public static func new(_ sport: Sport, on date: CalendarDate) -> CardioDraft {
        CardioDraft(details: PlanDetails(title: sport.rawValue.prefix(1).uppercased() + sport.rawValue.dropFirst(), date: date), sport: sport)
    }

    /// Swim distances stay in metres (pool lengths); every other sport uses the distance unit.
    public static func distanceUnit(_ sport: Sport, _ unit: DistanceUnit) -> LengthUnit {
        sport == .swim ? .m : LengthUnit(unit)
    }

    public static func distanceLabel(_ sport: Sport, _ unit: DistanceUnit) -> String {
        "Distance (\(distanceUnit(sport, unit).rawValue))"
    }

    /// The steps as typed text, from stored rows that arrive in any order. Each keeps its row's id as its
    /// key, and what a display rounds is kept beside the text (`LoadedValue`).
    public static func steps(from rows: [SessionStepRow], sport: Sport, units: Units) -> [DraftStep] {
        let lengthUnit = distanceUnit(sport, units.distance)

        func children(of parent: String?) -> [SessionStepRow] {
            rows.filter { $0.parentStepId == parent }.sorted { $0.position < $1.position }
        }
        func step(_ row: SessionStepRow, _ inner: [DraftStep]) -> DraftStep {
            let distance = row.distanceM.map { UnitFormat.distanceInputValue($0, lengthUnit) }
            let id = UUID(uuidString: row.id)
            return DraftStep(
                key: id ?? UUID(), rowId: id, stepType: row.stepType,
                repeatCount: row.repeatCount.map(String.init) ?? "",
                duration: row.durationS.map { DurationText.format(seconds: Double($0)) } ?? "",
                distance: distance ?? "", notes: row.notes ?? "", exerciseId: row.exerciseId,
                targets: targets(row.targets, pace: units.pace.forSport(sport.rawValue)), children: inner,
                loadedDistance: row.distanceM.flatMap { metres in
                    distance.map { LoadedValue(display: $0, stored: metres) }
                })
        }
        return children(of: nil).map { row in
            step(row, children(of: row.id).map { step($0, []) })
        }
    }

    /// A stored workout with its row ids. The steps arrive in any order.
    public init(_ plan: WorkoutPlan, units: Units) {
        let sport = plan.sport?.value ?? .other
        let rows = plan.plannedCardioSteps
        let steps = Self.steps(from: rows.map(SessionStepRow.init), sport: sport, units: units)

        var details = PlanDetails(plan)
        // The planned duration is filled in only when it is not the sum of the steps, so that the sum
        // is not frozen as if it had been typed.
        let total = CardioPlan.computedDuration(CardioPlan.tree(rows))
        if plan.plannedDurationS == total {
            details.durationMinutes = ""
            details.loadedDuration = nil
        }
        self.init(details: details, sport: sport, steps: steps)
    }

    /// Stored targets that fail the web app's schema are left out. A metric this build does not know
    /// is kept, so that an edit does not remove it.
    static func targets(_ stored: [CardioTarget], pace: PaceUnit) -> [DraftTarget] {
        stored.compactMap { target in
            guard target.metric.value != nil else {
                return DraftTarget(
                    metric: target.metric, low: JSNumber.string(target.low), high: JSNumber.string(target.high))
            }
            guard let valid = PlanTarget.parse([target]).first else { return nil }
            let isPace = valid.metric == .paceSPerKm
            let text: (Double) -> String = { isPace ? UnitFormat.paceToInput($0, pace) : JSNumber.string($0) }
            let low = text(valid.low)
            let high = text(valid.high)
            return DraftTarget(
                metric: target.metric, low: low, high: high,
                loadedLow: isPace ? LoadedValue(display: low, stored: valid.low) : nil,
                loadedHigh: isPace ? LoadedValue(display: high, stored: valid.high) : nil)
        }
    }

    /// Changes the sport. Distances move between metres (swim) and the distance unit, so that every
    /// length stays the same; text that is not a number stays as typed.
    public mutating func setSport(_ new: Sport, unit: DistanceUnit) {
        let from = Self.distanceUnit(sport, unit)
        let to = Self.distanceUnit(new, unit)
        sport = new
        guard from != to else { return }
        steps = steps.map { Self.converted($0, from: from, to: to) }
    }

    static func converted(_ step: DraftStep, from: LengthUnit, to: LengthUnit) -> DraftStep {
        var step = step
        var metres: Double?
        if let loaded = step.loadedDistance, loaded.display == jsTrim(step.distance) {
            metres = loaded.stored
        } else if case .number(let value) = PlanNumber.parse(step.distance) {
            metres = UnitFormat.toMetres(value, from)
        }
        if let metres {
            let text = UnitFormat.distanceInputValue(metres, to)
            if step.loadedDistance?.display == jsTrim(step.distance) {
                step.loadedDistance = LoadedValue(display: text, stored: metres)
            } else {
                step.loadedDistance = nil
            }
            step.distance = text
        }
        step.children = step.children.map { converted($0, from: from, to: to) }
        return step
    }
}

/// Typing a duration or a pace on a number pad.
public enum DurationTyping {
    /// Digits fill from the right, so 1 is "0:01", 10 "0:10" and 100 "1:00"; 5 or 6 digits are h:mm:ss.
    /// Other characters and leading zeros are dropped, digits past six are ignored, and no digits is "".
    public static func text(_ input: String) -> String {
        let digits = String(
            input.filter { $0.isASCII && $0.isNumber }.drop { $0 == "0" }.prefix(6))
        if digits.isEmpty { return "" }
        let seconds = DurationText.pad2(String(digits.suffix(2)))
        if digits.count <= 4 {
            let minutes = digits.count > 2 ? String(digits.dropLast(2)) : "0"
            return "\(minutes):\(seconds)"
        }
        return "\(digits.dropLast(4)):\(digits.dropLast(2).suffix(2)):\(seconds)"
    }
}
