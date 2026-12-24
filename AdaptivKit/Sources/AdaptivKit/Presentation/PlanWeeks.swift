import Foundation

// A proposal's workouts by week, as the web app's `plan/[proposalId]/weeks.tsx`: for the review of a
// new plan and for a coach proposal that adds workouts.

/// One step to do of a proposed workout, with repeats unrolled.
public struct PlanIntervalRow: Sendable, Equatable, Identifiable {
    public let id: String
    /// The step's type: "Warm-up".
    public let name: String
    public let movement: String?
    /// "round 2/4" inside a repeat.
    public let round: String?
    /// "HR Zone: 2 · Power: 200–220 W".
    public let targets: String?
    public let notes: String?
    /// "10:00 · 2 km"; "" with neither.
    public let amount: String
}

/// A workout the coach proposes.
public struct PlanWorkout: Sendable, Equatable, Identifiable {
    public enum Content: Sendable, Equatable {
        /// Without a link: a proposed exercise has no planned row yet.
        case strength([WorkoutDetail.Exercise])
        case cardio([PlanIntervalRow])
    }

    /// Its index in the list it came from.
    public let id: Int
    public let title: String
    /// "strength" or the sport.
    public let type: String
    /// "Sat 26 Dec 6:30 AM".
    public let date: String
    /// "Run · 30:00 · Base phase".
    public let meta: String
    public let instructions: String?
    public let content: Content
}

public struct PlanWeek: Sendable, Equatable, Identifiable {
    /// Its first day.
    public let id: CalendarDate
    /// "Mon 21 Dec – Sun 27 Dec".
    public let title: String
    /// "2 workouts".
    public let countText: String
    public let workouts: [PlanWorkout]

    /// The user's weeks in date order; workouts of one day keep their order.
    public static func weeks(
        _ workouts: [ScheduledWorkout], exercises: [PlanExercise], units: Units, weekStart: WeekStart,
        phases: [StoredPlan.Phase] = []
    ) -> [PlanWeek] {
        let library = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = workouts.enumerated().sorted { a, b in
            a.element.scheduledDate != b.element.scheduledDate
                ? a.element.scheduledDate < b.element.scheduledDate : a.offset < b.offset
        }
        var starts: [CalendarDate] = []
        var byStart: [CalendarDate: (end: CalendarDate, workouts: [PlanWorkout])] = [:]
        for (index, scheduled) in ordered {
            let date = scheduled.scheduledDate
            let range = (try? CalendarMath.weekRange(date, weekStart: weekStart)) ?? (date, date)
            if byStart[range.0] == nil {
                starts.append(range.0)
                byStart[range.0] = (range.1, [])
            }
            byStart[range.0]?.workouts.append(
                workout(
                    scheduled, index: index, library: library, units: units, phase: phase(of: date, in: phases)))
        }
        return starts.compactMap { start in
            guard let week = byStart[start] else { return nil }
            let count = week.workouts.count
            return PlanWeek(
                id: start, title: "\(day(start)) – \(day(week.end))",
                countText: "\(count) \(count == 1 ? "workout" : "workouts")", workouts: week.workouts)
        }
    }

    /// The phase that holds the day, both ends included; the one that starts first wins.
    static func phase(of date: CalendarDate, in phases: [StoredPlan.Phase]) -> StoredPlan.Phase? {
        var best: StoredPlan.Phase?
        for phase in phases where phase.startDate <= date && phase.endDate >= date {
            if let found = best, phase.startDate >= found.startDate { continue }
            best = phase
        }
        return best
    }

    private static func day(_ date: CalendarDate) -> String {
        DateText.formatCalendarDate(date.description, style: .weekday)
    }

    private static let sportLabels = ["run": "Run", "bike": "Bike", "swim": "Swim", "other": "Other"]

    private static func workout(
        _ scheduled: ScheduledWorkout, index: Int, library: [UUID: PlanExercise], units: Units,
        phase: StoredPlan.Phase?
    ) -> PlanWorkout {
        let workout = scheduled.workout
        let type: String
        let kindLabel: String
        let duration: Int?
        let content: PlanWorkout.Content
        switch workout.content {
        case .strength(let exercises):
            type = "strength"
            kindLabel = "Strength"
            duration = workout.plannedDurationS
            content = .strength(
                exercises.enumerated().map { position, exercise in
                    planned(exercise, workout: index, position: position, library: library, unit: units.weight)
                })
        case .cardio(let sport, let steps):
            type = sport.rawValue
            kindLabel = sportLabels[sport.rawValue] ?? sport.rawValue
            duration = computedDuration(steps) ?? workout.plannedDurationS
            content = .cardio(intervals(steps, sport: sport.rawValue, library: library, units: units))
        }
        var meta = [kindLabel]
        if let duration { meta.append(DurationText.format(seconds: Double(duration))) }
        if let phase {
            let label = phase.label ?? ""
            meta.append("\(label.isEmpty ? PlanText.phaseName(phase.name.rawValue) : label) phase")
        }
        var date = day(scheduled.scheduledDate)
        if let time = scheduled.scheduledTime {
            date += " \(TimeFormat.formatTime12(time.description) ?? "")"
        }
        return PlanWorkout(
            id: index, title: workout.title, type: type, date: date, meta: meta.joined(separator: " · "),
            instructions: workout.instructions.flatMap { $0.isEmpty ? nil : $0 }, content: content)
    }

    private static func planned(
        _ exercise: InputExercise, workout: Int, position: Int, library: [UUID: PlanExercise], unit: WeightUnit
    ) -> WorkoutDetail.Exercise {
        let known = library[exercise.exerciseId]
        let tags = known.map { [WorkoutDetail.categoryLabel($0.category.rawValue), $0.equipment] } ?? []
        // A proposed exercise has no id; one made of its place keeps the list steady.
        let bytes: uuid_t = (
            0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, UInt8(truncatingIfNeeded: workout >> 8),
            UInt8(truncatingIfNeeded: workout), 0, 0, UInt8(truncatingIfNeeded: position >> 8),
            UInt8(truncatingIfNeeded: position))
        return WorkoutDetail.Exercise(
            id: UUID(uuid: bytes), exerciseId: nil, name: known?.name ?? "Unknown exercise",
            tags: tags.compactMap { $0 }.filter { !$0.isEmpty }.map(WorkoutDetail.capitalizedWords),
            instructions: exercise.instructions.flatMap { $0.isEmpty ? nil : $0 },
            rest: exercise.restS.map(StrengthPlan.rest),
            sets: exercise.sets.map {
                StrengthPlan.setSummary(
                    reps: $0.targetReps, repsMax: $0.targetRepsMax, weightKg: $0.targetWeightKg, rpe: $0.targetRpe,
                    unit: unit)
            },
            cells: exercise.sets.map {
                SetCell(
                    reps: $0.targetReps, repsMax: $0.targetRepsMax, weightKg: $0.targetWeightKg, rpe: $0.targetRpe,
                    unit: unit, isBodyWeight: known?.isBodyWeight == true)
            })
    }

    /// The sum of the steps' times; nil as soon as one has none.
    static func computedDuration(_ steps: [InputStep]) -> Int? {
        if steps.isEmpty { return nil }
        var total = 0
        for step in steps {
            if step.isRepeat {
                guard let inner = computedDuration(step.children), let count = step.repeatCount else { return nil }
                total += inner * count
            } else {
                guard let seconds = step.durationS else { return nil }
                total += seconds
            }
        }
        return total
    }

    private static func intervals(
        _ steps: [InputStep], sport: String, library: [UUID: PlanExercise], units: Units
    ) -> [PlanIntervalRow] {
        let distanceUnit = UnitFormat.displayDistanceUnit(sport: sport, units.distance)
        func row(_ step: InputStep, id: String, round: String?) -> PlanIntervalRow {
            let targets = PlanTarget.parse(step.targets)
                .map { CardioPlan.targetSummary($0, paceUnit: units.pace.forSport(sport)) }
            return PlanIntervalRow(
                id: id, name: CardioPlan.stepTypeLabel(step.stepType.rawValue),
                movement: step.exerciseId.map { library[$0]?.name ?? "Unknown exercise" }, round: round,
                targets: targets.isEmpty ? nil : targets.joined(separator: " · "),
                notes: step.notes.flatMap { $0.isEmpty ? nil : $0 },
                amount: CardioPlan.amount(
                    durationS: step.durationS, distanceM: step.distanceM, distanceUnit: distanceUnit, sport: sport))
        }
        return steps.enumerated().flatMap { position, step -> [PlanIntervalRow] in
            guard step.isRepeat else { return [row(step, id: "s\(position)", round: nil)] }
            let count = max(0, step.repeatCount ?? 0)
            return (0..<count).flatMap { round in
                step.children.enumerated().map { child, inner in
                    row(inner, id: "s\(position).\(child):\(round + 1)", round: "round \(round + 1)/\(count)")
                }
            }
        }
    }
}
