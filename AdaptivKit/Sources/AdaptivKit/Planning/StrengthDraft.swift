import Foundation

// Port of `domain/plan/builder.ts` and of the state changes in `strength-builder.tsx`: the strength
// builder's form, where every number is the text that was typed.

public struct DraftSet: Sendable, Equatable, Identifiable {
    /// Only for the screen; not sent.
    public var key: UUID
    /// The stored row; nil for a new one.
    public var rowId: UUID?
    public var targetReps: String
    public var targetRepsMax: String
    /// In the profile's display unit.
    public var targetWeight: String
    public var targetRpe: String
    public var loadedWeight: LoadedValue?

    public var id: UUID { key }

    public init(
        key: UUID = UUID(), rowId: UUID? = nil, targetReps: String = "", targetRepsMax: String = "",
        targetWeight: String = "", targetRpe: String = "", loadedWeight: LoadedValue? = nil
    ) {
        self.key = key
        self.rowId = rowId
        self.targetReps = targetReps
        self.targetRepsMax = targetRepsMax
        self.targetWeight = targetWeight
        self.targetRpe = targetRpe
        self.loadedWeight = loadedWeight
    }
}

public struct DraftExercise: Sendable, Equatable, Identifiable {
    public var key: UUID
    public var rowId: UUID?
    public var exerciseId: UUID
    /// Seconds; "" means the library's default.
    public var restS: String
    public var instructions: String
    public var sets: [DraftSet]

    public var id: UUID { key }

    public static let instructionsLimit = 2000

    public init(
        key: UUID = UUID(), rowId: UUID? = nil, exerciseId: UUID, restS: String = "", instructions: String = "",
        sets: [DraftSet] = [DraftSet()]
    ) {
        self.key = key
        self.rowId = rowId
        self.exerciseId = exerciseId
        self.restS = restS
        self.instructions = instructions
        self.sets = sets
    }

    /// A newly picked exercise: the library's rest and one blank set.
    public init(picked: PickerExercise) {
        self.init(exerciseId: picked.id, restS: picked.defaultRestS.map(String.init) ?? "")
    }

    /// Copies the last set's values. It has no row id, so it is inserted as a new row.
    public mutating func addSet() {
        var next = sets.last ?? DraftSet()
        next.key = UUID()
        next.rowId = nil
        sets.append(next)
    }

    public mutating func removeSet(_ key: UUID) {
        sets.removeAll { $0.key == key }
    }

    /// Some set aims at "8 to 10" and not at one number.
    public var hasRepRange: Bool { sets.contains { !jsTrim($0.targetRepsMax).isEmpty } }

    /// Back to one number of reps.
    public mutating func clearRepRange() {
        for index in sets.indices { sets[index].targetRepsMax = "" }
    }

    /// The rest the card shows and the session would use: typed, else the library's, else 90 s.
    public func effectiveRestS(libraryDefault: Int?) -> Int {
        if jsTrim(restS).isEmpty { return libraryDefault ?? RestTime.defaultS }
        guard let value = PlanNumber.parse(restS).value, abs(value) < 1_000_000 else { return 0 }
        return Int(value)
    }
}

/// The rest timer's values (`domain/sessions/rest.ts`).
public enum RestTime {
    public static let defaultS = 90
    public static let maxS = 3600
    public static let stepS = 15
    /// 0 means "Off".
    public static let presetsS = [30, 60, 90, 120, 180, 0]

    public static func clamp(_ seconds: Int) -> Int { min(maxS, max(0, seconds)) }

    /// "1:30", or "Off".
    public static func value(_ seconds: Int) -> String {
        seconds <= 0 ? "Off" : "\(seconds / 60):\(CivilTime.pad(seconds % 60, 2))"
    }

    /// "Rest: 01:30", or "Rest: Off".
    public static func label(_ seconds: Int) -> String {
        guard seconds > 0 else { return "Rest: Off" }
        let clock = SessionClock.clock(seconds)
        return "Rest: " + String(repeating: "0", count: max(0, 5 - clock.count)) + clock
    }
}

public struct StrengthDraft: Sendable, Equatable {
    public static let maxExercises = 30
    public static let maxSets = 20

    public var details: PlanDetails
    public var exercises: [DraftExercise]

    public init(details: PlanDetails, exercises: [DraftExercise] = []) {
        self.details = details
        self.exercises = exercises
    }

    /// A new workout: the title is the type's name and nothing else is filled in.
    public static func new(on date: CalendarDate) -> StrengthDraft {
        StrengthDraft(details: PlanDetails(title: PlanType.strength.label, date: date))
    }

    /// A stored workout with its row ids; weights in the display unit.
    public init(_ plan: WorkoutPlan, unit: WeightUnit) {
        func text(_ value: Int?) -> String { value.map(String.init) ?? "" }
        self.init(
            details: PlanDetails(plan),
            exercises: plan.plannedExercises.sorted { $0.position < $1.position }.map { exercise in
                DraftExercise(
                    key: exercise.id, rowId: exercise.id, exerciseId: exercise.exerciseId,
                    restS: text(exercise.restS), instructions: exercise.instructions ?? "",
                    sets: exercise.plannedSets.sorted { $0.position < $1.position }.map { set in
                        let weight = set.targetWeightKg.map { JSNumber.string(UnitFormat.fromKg($0, unit)) }
                        return DraftSet(
                            key: set.id, rowId: set.id, targetReps: text(set.targetReps),
                            targetRepsMax: text(set.targetRepsMax), targetWeight: weight ?? "",
                            targetRpe: set.targetRpe.map(JSNumber.string) ?? "",
                            loadedWeight: set.targetWeightKg.flatMap { kg in
                                weight.map { LoadedValue(display: $0, stored: kg) }
                            })
                    })
            })
    }

    /// Picked exercises go to the end, in pick order; duplicates included.
    public mutating func add(_ picked: [PickerExercise]) {
        exercises.append(contentsOf: picked.map { DraftExercise(picked: $0) })
    }

    public mutating func removeExercise(_ key: UUID) {
        exercises.removeAll { $0.key == key }
    }

    /// Moves an exercise one place up (-1) or down (1); nothing at either end.
    public mutating func moveExercise(_ key: UUID, by offset: Int) {
        guard let index = exercises.firstIndex(where: { $0.key == key }),
            exercises.indices.contains(index + offset)
        else { return }
        exercises.swapAt(index, index + offset)
    }
}
