import Foundation

/// The draft as it would be saved, before it is checked: the web builder's payload. Two drafts with
/// the same payload save the same workout, which is how unsaved changes are found.
public struct StrengthPayload: Sendable, Equatable {
    public struct Set: Sendable, Equatable {
        public var id: UUID?
        public var targetReps: PlanNumber
        public var targetRepsMax: PlanNumber
        public var targetWeightKg: PlanNumber
        public var targetRpe: PlanNumber
    }

    public struct Exercise: Sendable, Equatable {
        public var id: UUID?
        public var exerciseId: UUID
        public var restS: PlanNumber
        public var instructions: String?
        public var sets: [Set]
    }

    public var title: String
    public var date: CalendarDate
    public var time: String?
    public var goalId: UUID?
    public var phaseId: UUID?
    public var durationS: PlanNumber
    public var instructions: String?
    public var exercises: [Exercise]
}

extension StrengthDraft {
    /// Positions follow array order.
    public func payload(unit: WeightUnit) -> StrengthPayload {
        StrengthPayload(
            title: details.title, date: details.date, time: details.time.isEmpty ? nil : details.time,
            goalId: details.goalId, phaseId: details.phaseId, durationS: details.durationSeconds,
            instructions: PlanDetails.text(details.instructions),
            exercises: exercises.map { exercise in
                StrengthPayload.Exercise(
                    id: exercise.rowId, exerciseId: exercise.exerciseId, restS: .parse(exercise.restS),
                    instructions: PlanDetails.text(exercise.instructions),
                    sets: exercise.sets.map { set in
                        StrengthPayload.Set(
                            id: set.rowId, targetReps: .parse(set.targetReps),
                            targetRepsMax: .parse(set.targetRepsMax), targetWeightKg: Self.kg(set, unit: unit),
                            targetRpe: .parse(set.targetRpe))
                    })
            })
    }

    private static func kg(_ set: DraftSet, unit: WeightUnit) -> PlanNumber {
        if let loaded = set.loadedWeight, loaded.display == jsTrim(set.targetWeight) {
            return .number(loaded.stored)
        }
        let typed = PlanNumber.parse(set.targetWeight)
        if case .number(let value) = typed { return .number(UnitFormat.toKg(value, unit)) }
        return typed
    }

    /// A rep range that is not one. As the server: the pair is compared whenever every value of the set
    /// is of the right type, also when one is out of range.
    private static func pairIsWrong(_ set: StrengthPayload.Set) -> Bool {
        for number in [set.targetReps, set.targetRepsMax] {
            if case .raw = number { return false }
            if let value = number.value, value != value.rounded() { return false }
        }
        for number in [set.targetWeightKg, set.targetRpe] {
            if case .raw = number { return false }
        }
        guard let max = set.targetRepsMax.value else { return false }
        return set.targetReps.value.map { max < $0 } ?? true
    }

    /// The workout to send, or what to fix: the server's rules (`domain/plan/schema.ts`) in the words
    /// of `plan-issues.ts`. The server checks again.
    /// - Parameter names: Exercise names, to say which exercise is meant.
    public func workout(unit: WeightUnit, names: [UUID: String]) throws(PlanProblems) -> ScheduledWorkout {
        let payload = payload(unit: unit)
        var problems = PlanProblems()

        /// Nil for nothing typed; records `line` for a value outside `range`.
        func whole(_ number: PlanNumber, _ range: ClosedRange<Int>, _ line: String) -> Int? {
            switch number {
            case .none: return nil
            case .number(let value)
            where value == value.rounded() && value >= Double(range.lowerBound) && value <= Double(range.upperBound):
                return Int(value)
            default:
                problems.add(line)
                return nil
            }
        }

        // In the order of the server's schema, which is the order the web app lists them in.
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
        let duration = whole(payload.durationS, 1...86_400, "Planned duration must be between 1 second and 24 hours.")

        let maxKg = 1000.0
        let weightRange = "0 to \(JSNumber.grouped(UnitFormat.fromKg(maxKg, unit))) \(unit.rawValue)"
        let exercises = payload.exercises.enumerated().map { index, exercise in
            let label = names[exercise.exerciseId].map { "Exercise \(index + 1) (\($0))" } ?? "Exercise \(index + 1)"
            let rest = whole(exercise.restS, 0...RestTime.maxS, "\(label): rest must be 0 to 60 minutes")
            if let text = exercise.instructions, jsTrim(text).utf16.count > DraftExercise.instructionsLimit {
                problems.add("\(label): notes must be 2,000 characters or fewer")
            }
            let sets = exercise.sets.enumerated().map { number, set in
                let place = "\(label), set \(number + 1)"
                let reps = whole(set.targetReps, 1...1000, "\(place): reps must be a whole number from 1 to 1,000")
                let max = whole(set.targetRepsMax, 1...1000, "\(place): max reps must be a whole number from 1 to 1,000")
                var weight: Double?
                switch set.targetWeightKg {
                case .none: break
                case .number(let value) where value >= 0 && value <= maxKg: weight = value
                default: problems.add("\(place): weight must be \(weightRange)")
                }
                var rpe: Double?
                switch set.targetRpe {
                case .none: break
                case .number(let value) where value >= 1 && value <= 10 && (value * 2).rounded() == value * 2:
                    rpe = value
                default: problems.add("\(place): RPE must be between 1 and 10 in steps of 0.5")
                }
                if Self.pairIsWrong(set) {
                    problems.add("\(place): max reps needs min reps, and must be at least the min reps")
                }
                return InputSet(id: set.id, targetReps: reps, targetRepsMax: max, targetWeightKg: weight, targetRpe: rpe)
            }
            if sets.count > Self.maxSets { problems.add("\(label): at most \(Self.maxSets) sets") }
            return InputExercise(
                id: exercise.id, exerciseId: exercise.exerciseId, restS: rest, instructions: exercise.instructions,
                sets: sets)
        }
        if exercises.count > Self.maxExercises {
            problems.add("A workout can have at most \(Self.maxExercises) exercises.")
        }

        guard problems.isEmpty else { throw problems }
        return ScheduledWorkout(
            workout: WorkoutDraft(
                title: payload.title, instructions: payload.instructions, plannedDurationS: duration,
                content: .strength(exercises)),
            scheduledDate: payload.date, scheduledTime: time, goalId: payload.goalId, phaseId: payload.phaseId)
    }
}
