import Foundation

/// The general workouts' list, in words. Port of `templates/page.tsx`.
public enum TemplateList {
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: UUID
        /// "strength", the cardio sport, or "other".
        public let type: String
        public let title: String
        /// "Run · 3 steps".
        public let meta: String
        public let isArchived: Bool
    }

    /// In the server's order: the last changed first.
    public static func rows(_ view: TemplatesViewData, showsArchived: Bool) -> [Row] {
        view.templates.filter { showsArchived || $0.archivedAt == nil }.map { item in
            let type = type(kind: item.kind, sport: item.sport)
            return Row(
                id: item.id, type: type, title: item.title,
                meta: "\(type == "strength" ? "Strength" : HomeText.sportLabel(type)) · \(item.summary)", isArchived: item.archivedAt != nil)
        }
    }

    public static func emptyText(showsArchived: Bool) -> String {
        showsArchived
            ? "No saved or archived workouts yet."
            : "No saved workouts. Create one to reuse it on any day."
    }

    static func type(kind: ServerValue<WorkoutKind>, sport: ServerValue<Sport>?) -> String {
        kind.value == .strength ? "strength" : sport?.rawValue ?? "other"
    }
}

/// What a general workout's screen shows. Port of `templates/[id]/page.tsx`.
public struct TemplateDetail: Sendable, Equatable {
    public enum Plan: Sendable, Equatable {
        case strength(WorkoutDetail.Strength)
        case cardio(WorkoutDetail.Cardio, PlannedCardioTotals)
    }

    public struct Upcoming: Sendable, Equatable, Identifiable {
        public let id: UUID
        /// "25 Dec 2026 7:00 AM".
        public let date: String
        /// Only for one that is running.
        public let status: String?
    }

    public struct SessionRow: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let date: String
        public let summary: String
        public let status: String
    }

    public let title: String
    public let type: String
    public let sport: String?
    /// "Strength", or the sport.
    public let subtitle: String
    public let isArchived: Bool
    public let instructions: String?
    public let plan: Plan
    public let upcoming: [Upcoming]
    public let sessions: [SessionRow]
    public let nextCursor: String?
    public let timezone: String

    public init(_ view: TemplateDetailViewData, now: Date = Date()) {
        let template = view.template
        let workout = template.payload
        title = template.title
        type = TemplateList.type(kind: template.kind, sport: template.sport)
        sport = template.sport?.rawValue
        subtitle = template.kind.value == .strength ? "Strength" : template.sport.map { HomeText.sportLabel($0.rawValue) } ?? "Cardio"
        isArchived = template.archivedAt != nil
        instructions = workout.instructions.flatMap { $0.isEmpty ? nil : $0 }

        switch workout.content {
        case .strength(let exercises):
            plan = .strength(
                WorkoutDetail.strength(
                    Self.rows(exercises), library: view.exercises, unit: view.units.weight))
        case .cardio(_, let steps):
            let rows = Self.rows(steps)
            let sport = template.sport?.rawValue
            let unit = UnitFormat.displayDistanceUnit(sport: sport, view.units.distance)
            plan = .cardio(
                WorkoutDetail.cardio(
                    rows, sport: sport, plannedDurationS: workout.plannedDurationS, library: view.exercises,
                    units: view.units),
                CardioPlan.totals(
                    rows, plannedDurationS: workout.plannedDurationS, distanceUnit: unit, sport: sport))
        }

        upcoming = view.upcoming.map { item in
            var date = DateText.formatCalendarDate(item.scheduledDate.description)
            if let time = TimeFormat.formatTime12(item.scheduledTime) { date += " \(time)" }
            return Upcoming(
                id: item.id, date: date,
                status: item.status.value == .inProgress ? HomeText.statusLabel(item.status.rawValue) : nil)
        }
        sessions = view.sessions.map { session in
            SessionRow(
                id: session.id,
                date: DateText.formatDateTime(
                    session.startedAt.date.ISO8601Format(), timeZone: view.timezone, now: now)
                    ?? CardioPlan.missing,
                summary: Self.summary(session, sport: template.sport?.rawValue, unit: view.units.distance),
                status: HomeText.statusLabel(session.status.rawValue))
        }
        nextCursor = view.nextCursor
        timezone = view.timezone
    }

    /// What was done. A value that is missing is a dash, never 0.
    static func summary(_ session: TemplateDetailViewData.Session, sport: String?, unit: DistanceUnit) -> String {
        func count(_ value: Int?, _ word: String) -> String {
            guard let value else { return "\(CardioPlan.missing) \(word)s" }
            return "\(value) \(word)\(value == 1 ? "" : "s")"
        }
        if session.kind.value == .strength {
            return "\(count(session.exerciseCount, "exercise")) · \(count(session.setCount, "set"))"
        }
        let duration = session.cardioDurationS ?? session.activeDurationS.map(Double.init)
        let time = duration.map { DurationText.format(seconds: $0) } ?? CardioPlan.missing
        let distance =
            session.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, unit) } ?? CardioPlan.missing
        return "\(time) · \(distance)"
    }

    /// An id that stays the same from one reading to the next; stored general workouts have none.
    private static func rowId(_ number: Int) -> UUID {
        let digits = String(number)
        let tail = String(repeating: "0", count: max(0, 12 - digits.count)) + digits
        return UUID(uuidString: "00000000-0000-4000-9000-\(tail)") ?? UUID()
    }

    static func rows(_ exercises: [InputExercise]) -> [PlannedExercise] {
        exercises.enumerated().map { index, exercise in
            PlannedExercise(
                id: rowId(index * 1000), exerciseId: exercise.exerciseId, position: index, restS: exercise.restS,
                instructions: exercise.instructions,
                plannedSets: exercise.sets.enumerated().map { number, set in
                    PlannedSet(
                        id: rowId(index * 1000 + number + 1), position: number, targetReps: set.targetReps,
                        targetRepsMax: set.targetRepsMax, targetWeightKg: set.targetWeightKg,
                        targetRpe: set.targetRpe)
                })
        }
    }

    /// The nested steps as the flat rows of a planned workout.
    static func rows(_ steps: [InputStep]) -> [CardioStep] {
        var rows: [CardioStep] = []
        func add(_ step: InputStep, id: UUID, parent: UUID?, position: Int) {
            rows.append(
                CardioStep(
                    id: id, parentStepId: parent, position: position, stepType: step.stepType,
                    repeatCount: step.repeatCount, durationS: step.durationS, distanceM: step.distanceM,
                    notes: step.notes, targets: step.targets, exerciseId: step.exerciseId))
        }
        for (index, step) in steps.enumerated() {
            let id = rowId(index * 1000)
            add(step, id: id, parent: nil, position: index)
            for (number, child) in step.children.enumerated() {
                add(child, id: rowId(index * 1000 + number + 1), parent: id, position: number)
            }
        }
        return rows
    }
}
