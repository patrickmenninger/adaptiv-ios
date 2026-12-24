import Foundation

// Port of `templateToBuilderState` (`domain/plan/template.ts`): a general workout in a builder's
// form. It has no day, so `date` only fills the field that a general workout never sends. Row ids
// are not stored with general workouts; one that is there all the same is kept.

extension StrengthDraft {
    public init(template workout: WorkoutDraft, units: Units, date: CalendarDate) {
        func text(_ value: Int?) -> String { value.map(String.init) ?? "" }
        var exercises: [InputExercise] = []
        if case .strength(let stored) = workout.content { exercises = stored }
        self.init(
            details: PlanDetails(template: workout, date: date),
            exercises: exercises.map { exercise in
                DraftExercise(
                    rowId: exercise.id, exerciseId: exercise.exerciseId, restS: text(exercise.restS),
                    instructions: exercise.instructions ?? "",
                    sets: exercise.sets.map { set in
                        let weight = set.targetWeightKg.map {
                            JSNumber.string(UnitFormat.fromKg($0, units.weight))
                        }
                        return DraftSet(
                            rowId: set.id, targetReps: text(set.targetReps),
                            targetRepsMax: text(set.targetRepsMax), targetWeight: weight ?? "",
                            targetRpe: set.targetRpe.map(JSNumber.string) ?? "",
                            loadedWeight: set.targetWeightKg.flatMap { kg in
                                weight.map { LoadedValue(display: $0, stored: kg) }
                            })
                    })
            })
    }
}

extension CardioDraft {
    /// Nil for a strength workout or a sport this build does not know, which would be saved as another.
    public init?(template workout: WorkoutDraft, units: Units, date: CalendarDate) {
        guard case .cardio(let stored, let steps) = workout.content, let sport = stored.value else { return nil }
        let lengthUnit = Self.distanceUnit(sport, units.distance)

        func draft(_ step: InputStep) -> DraftStep {
            let distance = step.distanceM.map { UnitFormat.distanceInputValue($0, lengthUnit) }
            return DraftStep(
                rowId: step.id, stepType: step.stepType, repeatCount: step.repeatCount.map(String.init) ?? "",
                duration: step.durationS.map { DurationText.format(seconds: Double($0)) } ?? "",
                distance: distance ?? "", notes: step.notes ?? "", exerciseId: step.exerciseId,
                targets: Self.targets(step.targets, pace: units.pace.forSport(sport.rawValue)), children: step.children.map(draft),
                loadedDistance: step.distanceM.flatMap { metres in
                    distance.map { LoadedValue(display: $0, stored: metres) }
                })
        }

        var details = PlanDetails(template: workout, date: date)
        // Filled in only when it is not the sum of the steps, as for a planned workout.
        if let planned = workout.plannedDurationS, planned == PlanSaves.total(steps) {
            details.durationMinutes = ""
            details.loadedDuration = nil
        }
        self.init(details: details, sport: sport, steps: steps.map(draft))
    }
}

extension PlanDetails {
    init(template workout: WorkoutDraft, date: CalendarDate) {
        let minutes = workout.plannedDurationS.map {
            JSNumber.string(JSNumber.round(Double($0) / 60 * 10) / 10)
        }
        self.init(
            title: workout.title, date: date, durationMinutes: minutes ?? "",
            instructions: workout.instructions ?? "",
            loadedDuration: workout.plannedDurationS.flatMap { seconds in
                minutes.map { LoadedValue(display: $0, stored: Double(seconds)) }
            })
    }
}
