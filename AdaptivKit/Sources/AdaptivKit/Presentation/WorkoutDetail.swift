import Foundation

/// What the workout screen shows, in words. Port of `workouts/[id]/page.tsx`, the Garmin activity and
/// recommendation cards it uses, and `deleteWarning` of `domain/plan/workout-menu.ts`.
public struct WorkoutDetail: Sendable, Equatable {
    public struct Exercise: Sendable, Equatable, Identifiable {
        /// The planned exercise's id.
        public let id: UUID
        /// Nil when the answer does not name the exercise, which then has no page.
        public let exerciseId: UUID?
        public let name: String
        public let tags: [String]
        public let instructions: String?
        public let rest: String?
        public let sets: [String]
        public let cells: [SetCell]
    }

    public struct Strength: Sendable, Equatable {
        public let stats: PlannedStrengthStats
        public let exercises: [Exercise]
        public let muscles: MuscleSummary
        /// "45m".
        public let plannedTime: String?
    }

    public struct Stat: Sendable, Equatable {
        public let label: String
        public let value: String
        public let unit: String
        /// "est." on a typed time that the steps do not add up to.
        public let note: String?
    }

    public struct Cardio: Sendable, Equatable {
        public let stats: [Stat]
        public let tree: [StepNode]
        public let chart: StructureChart.Layout
        public let labels: StructureChart.AxisLabels
        public let distanceUnit: DistanceUnit
        public let paceUnit: PaceUnit
        public let overlayNote: String
        public let shape: WorkoutShape
        public let items: [StepItem]
        /// "56m": the typed time, else the sum of the steps.
        public let plannedTime: String?
        /// "56 min" or "about 35 min", under the end of the shape; "" when it is not known.
        public let end: String
    }

    public enum Plan: Sendable, Equatable {
        case strength(Strength)
        case cardio(Cardio)
    }

    public struct Linked: Sendable, Equatable {
        public let activityId: UUID
        public let badge: String
        public let sport: String
        /// "" when Garmin reported no value.
        public let line: String
    }

    public struct Note: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let severity: String
        public let severityLabel: String
        public let date: String?
        public let title: String
        public let body: String
    }

    public struct SessionRow: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let date: String
        public let status: String
    }

    public struct Link: Sendable, Equatable {
        public let id: UUID
        public let name: String
    }

    public let title: String
    /// "strength", the cardio sport, or "other".
    public let type: String
    public let sport: String?
    public let status: String
    public let statusLabel: String
    /// Strength: "Strength • 24 Oct 2026 6:30 AM". Cardio: "Thu 10 Dec · 6:30 AM".
    public let subtitle: String
    /// "Wednesday 23 December, 6:10 AM".
    public let when: String
    /// How it stands, when it is not simply planned: "Skipped".
    public let stateLine: String?
    /// By exercise: "80 kg × 6".
    public let last: [UUID: String]
    public let instructions: String?
    public let plan: Plan
    /// "Revision 2 · Originally scheduled 24 Oct 2026".
    public let revisionLine: String
    public let template: Link?
    public let goal: Link?
    public let phase: String?
    public let reason: String?
    public let replacingWorkoutId: UUID?
    public let linked: Linked?
    public let notes: [Note]
    public let sessions: [SessionRow]
    public let historyTitle: String
    public let history: [String]
    public let timezone: String
    public let deleteWarning: [String]
    public let canStart: Bool
    public let activeSessionId: UUID?
    /// The actions this build knows, in the server's order.
    public let actions: [WorkoutViewData.MenuAction]
    public let revision: Int
    public let scheduledDate: CalendarDate

    public var isCardio: Bool {
        if case .cardio = plan { true } else { false }
    }

    public init(_ view: WorkoutViewData) {
        let workout = view.workout
        let isStrength = workout.kind.value == .strength
        let sport = workout.sport?.rawValue
        title = workout.title
        self.sport = sport
        type = isStrength ? "strength" : sport ?? "other"
        status = workout.status.rawValue
        statusLabel = HomeText.statusLabel(workout.status.rawValue, replaced: view.replaced)

        let time = TimeFormat.formatTime12(workout.scheduledTime)
        let isUnplanned = workout.origin.value?.isUnplanned == true
        if isStrength {
            var day = DateText.formatCalendarDate(workout.scheduledDate.description)
            if let time { day += " \(time)" }
            subtitle = (["Strength", day] + (isUnplanned ? ["Unplanned"] : [])).joined(separator: " • ")
        } else {
            let day = DateText.formatCalendarDate(workout.scheduledDate.description, style: .weekday)
            subtitle = [day, time, isUnplanned ? "Unplanned" : nil].compactMap { $0 }.joined(separator: " · ")
        }
        when = [HomeText.fullDate(workout.scheduledDate), time].compactMap { $0 }.joined(separator: ", ")
        let state = [
            workout.status.value == .planned ? nil : statusLabel, isUnplanned ? "Not in the plan" : nil,
        ].compactMap { $0 }
        stateLine = state.isEmpty ? nil : state.joined(separator: ", ")
        last = Dictionary(
            (view.last ?? [:]).compactMap { id, set in UUID(uuidString: id).map { ($0, set.text(view.units.weight)) } },
            uniquingKeysWith: { first, _ in first })
        instructions = workout.instructions.flatMap { $0.isEmpty ? nil : $0 }
        plan = isStrength ? .strength(Self.strength(view)) : .cardio(Self.cardio(view))

        var revisionText = "Revision \(workout.revision)"
        if workout.originalScheduledDate != workout.scheduledDate {
            let original = DateText.formatCalendarDate(workout.originalScheduledDate.description)
            revisionText += " · Originally scheduled \(original)"
        }
        revisionLine = revisionText
        if let id = workout.templateId, let name = view.templateTitle, !name.isEmpty {
            template = Link(id: id, name: name)
        } else {
            template = nil
        }
        goal = view.goal.map { Link(id: $0.id, name: $0.name) }
        phase = view.phaseName?.rawValue
        reason = workout.statusReason.flatMap { $0.isEmpty ? nil : $0 }
        replacingWorkoutId = view.replaced ? workout.replacedByPlannedWorkoutId : nil

        linked = view.linkedActivity.map { Self.linked($0, unit: view.units.distance) }
        notes = Self.notes(view.recommendations)
        sessions = view.sessions.map { session in
            SessionRow(
                id: session.id,
                date: DateText.today(in: view.timezone, now: session.startedAt.date)?.description
                    ?? CardioPlan.missing,
                status: HomeText.statusLabel(session.status.rawValue))
        }
        let count = view.revisions.count
        historyTitle = "Plan history (\(count) \(count == 1 ? "change" : "changes"))"
        history = view.revisions.map { revision in
            let when =
                TimeFormat.mediumDateTime12(revision.createdAt.date, timeZone: view.timezone)
                ?? CardioPlan.missing
            var line = "Revision \(revision.revision) · \(when) · \(revision.changeSource.rawValue)"
            if let reason = revision.reason, !reason.isEmpty { line += " · \(reason)" }
            return line
        }
        timezone = view.timezone
        deleteWarning = Self.warning(view.deleteSummary)
        canStart = view.canStart
        activeSessionId = view.activeSession?.id
        actions = view.menuActions.compactMap(\.value)
        revision = workout.revision
        scheduledDate = workout.scheduledDate
    }

    // MARK: - Plan

    private static func names(_ exercises: [PlanExercise]) -> [UUID: String] {
        Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private static func strength(_ view: WorkoutViewData) -> Strength {
        strength(
            view.workout.plannedExercises, plannedDurationS: view.workout.plannedDurationS, library: view.exercises,
            unit: view.units.weight)
    }

    /// Also a general workout's exercises (`TemplateDetail`).
    static func strength(
        _ rows: [PlannedExercise], plannedDurationS: Int? = nil, library known: [PlanExercise], unit: WeightUnit
    ) -> Strength {
        let library = Dictionary(known.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let planned = rows.sorted { $0.position < $1.position }
        let exercises = planned.map { exercise in
            let known = library[exercise.exerciseId]
            let tags = known.map { [categoryLabel($0.category.rawValue), $0.equipment] } ?? []
            return Exercise(
                id: exercise.id,
                exerciseId: known?.id,
                name: known?.name ?? "Unknown exercise",
                tags: tags.compactMap { $0 }.filter { !$0.isEmpty }.map(capitalizedWords),
                instructions: exercise.instructions.flatMap { $0.isEmpty ? nil : $0 },
                rest: exercise.restS.map(StrengthPlan.rest),
                sets: exercise.plannedSets.sorted { $0.position < $1.position }
                    .map { StrengthPlan.setSummary($0, unit: unit) },
                cells: exercise.plannedSets.sorted { $0.position < $1.position }.map {
                    SetCell($0, unit: unit, isBodyWeight: known?.isBodyWeight == true)
                })
        }
        let muscles = MuscleSummary(
            planned.map { exercise in
                let known = library[exercise.exerciseId]
                return MuscleSummary.Block(
                    exerciseName: known?.name ?? "Unknown exercise",
                    primary: known?.primaryMuscles?.compactMap(\.value),
                    secondary: known?.secondaryMuscles?.compactMap(\.value),
                    sets: exercise.plannedSets.count)
            })
        return Strength(
            stats: StrengthPlan.stats(planned, unit: unit), exercises: exercises, muscles: muscles,
            plannedTime: plannedDurationS.map { HomeText.hoursMinutes(Double($0)) })
    }

    private static func cardio(_ view: WorkoutViewData) -> Cardio {
        cardio(
            view.workout.plannedCardioSteps, sport: view.workout.sport?.rawValue,
            plannedDurationS: view.workout.plannedDurationS, library: view.exercises, units: view.units,
            last: view.lastSteps ?? [:])
    }

    /// Also a general workout's steps (`TemplateDetail`).
    static func cardio(
        _ steps: [CardioStep], sport: String?, plannedDurationS: Int?, library: [PlanExercise], units: Units,
        last: [String: StepAverages] = [:]
    ) -> Cardio {
        let unit = UnitFormat.displayDistanceUnit(sport: sport, units.distance)
        let names = names(library)
        let tree = CardioPlan.tree(steps, names: names)
        let intervals = CardioPlan.intervals(steps, names: names)
        let totals = CardioPlan.totals(
            steps, plannedDurationS: plannedDurationS, distanceUnit: unit, sport: sport)
        // A typed planned time is an estimate unless the steps add up to it.
        let isEstimated =
            plannedDurationS != nil && CardioPlan.computedDuration(tree) != plannedDurationS
        let shape = WorkoutShape(
            intervals.map(StructureChart.Step.init), sport: sport.flatMap(Sport.init(rawValue:)) ?? .other, unit: unit,
            paceUnit: units.pace.forSport(sport))
        let seconds = plannedDurationS.map(Double.init) ?? shape.seconds
        var stats: [Stat] = []
        if totals.distance != CardioPlan.missing { stats.append(split("Distance", totals.distance)) }
        if totals.duration != CardioPlan.missing {
            stats.append(split("Time", totals.duration, note: isEstimated ? "est." : nil))
        }
        stats.append(Stat(label: "Steps", value: String(intervals.count), unit: "", note: nil))
        return Cardio(
            stats: stats, tree: tree,
            chart: StructureChart.layout(
                intervals.map(StructureChart.Step.init), plannedTotalS: plannedDurationS.map(Double.init)),
            labels: StructureChart.axisLabels(tree, unit: unit, sport: sport),
            distanceUnit: unit, paceUnit: units.pace.forSport(sport), overlayNote: CardioPlan.overlayNote(sport: sport),
            shape: shape,
            items: CardioPlan.items(
                tree, sport: sport, distanceUnit: unit, paceUnit: units.pace.forSport(sport), last: last),
            plannedTime: seconds.map(HomeText.hoursMinutes),
            end: seconds.map { "\(shape.isAbout ? "about " : "")\(WorkoutShape.minutes(Int($0)))" } ?? "")
    }

    /// "10 km" is the value "10" and the unit "km"; a value without a unit stays whole.
    private static func split(_ label: String, _ text: String, note: String? = nil) -> Stat {
        guard let space = text.lastIndex(of: " ") else {
            return Stat(label: label, value: text, unit: "", note: note)
        }
        return Stat(
            label: label, value: String(text[..<space]), unit: String(text[text.index(after: space)...]), note: note)
    }

    static func categoryLabel(_ category: String) -> String {
        let labels = [
            "upper_push": "Upper push", "upper_pull": "Upper pull", "lower": "Lower body", "core": "Core",
            "full_body": "Full body", "olympic": "Olympic lifts", "conditioning": "Conditioning",
            "mobility": "Mobility", "other": "Other",
        ]
        return labels[category] ?? category
    }

    /// CSS `text-transform: capitalize`: the first letter of each word, the rest as they are.
    static func capitalizedWords(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false)
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    // MARK: - Cards

    /// A value Garmin did not report is left out, never 0. A distance of 0 is none.
    private static func linked(_ linked: LinkedActivity, unit: DistanceUnit) -> Linked {
        let activity = linked.activity
        var parts: [String] = []
        if let distance = activity.distanceM, distance > 0 {
            parts.append(
                UnitFormat.formatSportDistance(
                    JSNumber.round(distance), sport: ActivityText.workoutType(activity.sport), unit))
        }
        if let duration = activity.durationS {
            parts.append(DurationText.format(seconds: JSNumber.round(duration)))
        }
        if let heartRate = activity.avgHrBpm {
            parts.append("avg \(JSNumber.string(JSNumber.round(heartRate))) bpm")
        }
        return Linked(
            activityId: activity.id,
            badge: linked.linkStatus.value == .confirmed ? "Confirmed" : "Suggested",
            sport: ActivityText.sportLabel(activity.sport),
            line: parts.joined(separator: " · "))
    }

    /// Most important first, then by date (undated last), then as received.
    static func notes(_ items: [Recommendation]) -> [Note] {
        func rank(_ item: Recommendation) -> Int {
            switch item.severity.value {
            case .important: 2
            case .caution: 1
            case .info: 0
            case nil: -1
            }
        }
        return items.enumerated()
            .sorted { lhs, rhs in
                let (a, b) = (lhs.element, rhs.element)
                if rank(a) != rank(b) { return rank(a) > rank(b) }
                let (dayA, dayB) = (a.date?.description ?? "9999-99-99", b.date?.description ?? "9999-99-99")
                return dayA != dayB ? dayA < dayB : lhs.offset < rhs.offset
            }
            .map { _, item in
                let labels = ["info": "Info", "caution": "Caution", "important": "Important"]
                return Note(
                    id: item.id, severity: item.severity.rawValue,
                    severityLabel: labels[item.severity.rawValue] ?? item.severity.rawValue,
                    date: item.date.map { DateText.formatCalendarDate($0.description) },
                    title: item.title, body: item.body)
            }
    }

    /// The confirmation text for deleting a workout; paragraphs, in order.
    public static func warning(_ summary: DeleteSummary) -> [String] {
        func day(_ date: CalendarDate?) -> String? {
            date.map { DateText.formatCalendarDate($0.description) }
        }
        func from(_ date: CalendarDate?) -> String {
            day(date).map { " from \($0)" } ?? ""
        }
        var lines = ["Its plan history goes too. This can't be undone."]
        if summary.garmin.count == 1 {
            let when = day(summary.garmin.latestDate).map { " (\($0))" } ?? ""
            lines.append(
                "The session recorded on Garmin\(when) will be removed and its Garmin activity unlinked. The activity itself is kept."
            )
        } else if summary.garmin.count > 1 {
            lines.append(
                "The \(summary.garmin.count) sessions recorded on Garmin will be removed and their Garmin activities unlinked. The activities themselves are kept."
            )
        }
        let strength = summary.loggedStrength
        let sets = "\(strength.setCount) \(strength.setCount == 1 ? "set" : "sets")"
        if strength.count == 1 {
            lines.append("Your logged session\(from(strength.latestDate)) and its \(sets) will be deleted too.")
        } else if strength.count > 1 {
            lines.append("Your \(strength.count) logged sessions and their \(sets) will be deleted too.")
        }
        let cardio = summary.loggedCardio
        if cardio.count == 1 {
            lines.append("Your logged session\(from(cardio.latestDate)) will be deleted too.")
        } else if cardio.count > 1 {
            lines.append("Your \(cardio.count) logged sessions will be deleted too.")
        }
        if summary.linkedActivities == 1 {
            lines.append("Its Garmin activity will be unlinked and kept.")
        } else if summary.linkedActivities > 1 {
            lines.append("Their \(summary.linkedActivities) Garmin activities will be unlinked and kept.")
        }
        if summary.origin.value == .coach { lines.append("Your coach planned this workout.") }
        return lines
    }
}
