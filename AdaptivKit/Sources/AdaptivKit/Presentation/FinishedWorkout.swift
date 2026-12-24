import Foundation

/// The page of one workout session: the web app's `sessions/[id]`. Worked out once per
/// answer, because a recording has thousands of samples.
///
/// Holds Garmin activity data, so it is only kept in memory (rule P34-2).
public enum FinishedWorkoutPage: Sendable, Equatable {
    /// In progress or paused: not shown as finished.
    case running(LiveSessionView)
    case finished(FinishedWorkout)

    public init(_ data: SessionViewData) {
        switch data {
        case .live(let live): self = .running(live)
        case .finishedStrength(let view): self = .finished(FinishedWorkout(view))
        case .finishedCardio(let view): self = .finished(FinishedWorkout(view))
        }
    }
}

public struct FinishedWorkout: Sendable, Equatable {
    public enum Tone: Sendable, Equatable {
        case good, warning, muted
    }

    public struct Header: Sendable, Equatable {
        /// "✓ Completed", or the status.
        public let status: String
        public let tone: Tone
        public let title: String
        /// "strength" or the cardio sport.
        public let type: String
        /// Nil for a timezone this device does not know.
        public let date: String?
        /// "Wednesday 23 December, 6:10 AM".
        public let when: String
        /// How it ended, when it was not simply completed: "Incomplete".
        public let stateLine: String?
    }

    /// Calculated by Adaptiv.
    public struct Records: Sendable, Equatable {
        public let title: String
        /// What they were worked out from.
        public let source: String
        public let lines: [RecordLine]
    }

    public struct PlanCard: Sendable, Equatable {
        public let text: String
        public let planId: UUID
        /// Nil for a plan that was not made from a general workout.
        public let templateId: UUID?

        /// A plan from a general workout opens that one.
        public var linkLabel: String { templateId == nil ? "View planned workout" : "View general workout" }
    }

    public struct Change: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let label: String
        /// "Back Squat · set 2"; nil when the change names no planned exercise.
        public let target: String?
        public let reason: String?
    }

    public struct Note: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let severity: ServerValue<Severity>
        public let label: String
        public let date: String?
        public let title: String
        public let body: String
    }

    public struct Garmin: Sendable, Equatable {
        public let activityId: UUID
        /// "Confirmed" or "Suggested".
        public let status: String
        public let isSuggested: Bool
        /// Sport, then what Garmin reported.
        public let summary: String
        public let content: GarminDetailContent
    }

    public struct Field: Sendable, Equatable, Identifiable {
        public let label: String
        public let value: String
        public var id: String { label }

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public enum Content: Sendable, Equatable {
        case strength(FinishedStrength)
        case cardio(FinishedCardio)
    }

    public static let recordsUnreadableText = "New records could not be read."
    public static let noNotesText = "No notes for this workout."

    public let sessionId: UUID
    public let header: Header
    /// Nil with none, and when they could not be read.
    public let records: Records?
    public let recordsUnreadable: Bool
    /// "Started 3 Dec 2026, 6:30 PM".
    public let started: String?
    public let endedEarly: String?
    public let content: Content
    public let plan: PlanCard?
    public let changes: [Change]
    /// The most important first.
    public let recommendations: [Note]
    public let garmin: Garmin?
    /// Only what was entered.
    public let notes: [Field]
    public let generalNotes: String?
    public let timezoneNote: String
    public let actions: FinishedActions
    /// The records with a screen of their own.
    public let moments: [RecordMoment]

    init(_ view: FinishedStrengthView) {
        let nameOf = Self.names(view.exercises)
        let records = view.newRecords.map {
            RecordFormat.newStrengthLines($0, nameOf: nameOf, unit: view.units.weight)
        }
        let isGarmin = view.session.source == .known(.garmin)
        self.init(
            session: view.session, type: "strength", plan: view.plan, planAt: view.planAt,
            deviations: view.deviations, recommendations: view.recommendations, nameOf: nameOf,
            timezone: view.timezone, units: view.units, records: records, recordsSource: "from your logged sets",
            fromGarmin: isGarmin, linkStatus: view.linkStatus, activity: view.activity, samples: view.samples,
            content: .strength(FinishedStrength(view)), actions: .strength(view),
            moments: RecordMoment.all(view.newRecords ?? [], nameOf: nameOf, unit: view.units.weight))
    }

    init(_ view: FinishedCardioView) {
        let isGarmin = view.session.source == .known(.garmin)
        let confirmed = view.linkStatus == .known(.confirmed) && view.activity != nil
        self.init(
            session: view.session, type: view.plan?.sport?.rawValue ?? "other", plan: view.plan,
            planAt: view.planAt, deviations: view.deviations, recommendations: view.recommendations,
            nameOf: Self.names(view.exercises), timezone: view.timezone, units: view.units,
            records: view.newRecords.map(RecordFormat.newCardioLines),
            recordsSource: confirmed ? "calculated from Garmin data" : "from your results",
            fromGarmin: isGarmin && view.results == nil, linkStatus: view.linkStatus, activity: view.activity,
            samples: view.samples, content: .cardio(FinishedCardio(view)), actions: .cardio(view),
            moments: RecordMoment.all(view.newRecords ?? []))
    }

    private init(
        session: SessionInfo, type: String, plan: PlanNow?, planAt: PlanAt?, deviations: [Deviation],
        recommendations: [Recommendation], nameOf: (UUID) -> String, timezone: String, units: Units,
        records: [RecordLine]?, recordsSource: String, fromGarmin: Bool,
        linkStatus: ServerValue<LinkedActivity.Status>?, activity: GarminActivity?, samples: ActivitySamples?,
        content: Content, actions: FinishedActions, moments: [RecordMoment]
    ) {
        sessionId = session.id
        self.actions = actions
        self.moments = moments
        let completed = session.status == .known(.completed)
        header = Header(
            status: completed ? "✓ Completed" : HomeText.statusLabel(session.status.rawValue),
            tone: completed ? .good : session.status == .known(.incomplete) ? .warning : .muted,
            title: plan?.title ?? "Unplanned workout", type: type,
            date: SessionText.cardioDateLabel(session.startedAt.date, timeZone: timezone),
            when: [
                DateText.today(in: timezone, now: session.startedAt.date).map(HomeText.fullDate),
                TimeFormat.formatInstantTime12(session.startedAt.date, timeZone: timezone),
            ].compactMap { $0 }.joined(separator: ", "),
            stateLine: completed ? nil : HomeText.statusLabel(session.status.rawValue))
        self.records = records.flatMap { lines in
            lines.isEmpty
                ? nil
                : Records(
                    title: lines.count == 1 ? "New record" : "New records", source: recordsSource, lines: lines)
        }
        recordsUnreadable = records == nil
        started = TimeFormat.mediumDateTime12(session.startedAt.date, timeZone: timezone).map {
            "Started \($0)\(fromGarmin ? " · Recorded on Garmin" : "")"
        }
        if session.status == .known(.incomplete), let reason = session.statusReason, !reason.isEmpty {
            endedEarly = "Ended early: \(reason)"
        } else {
            endedEarly = nil
        }
        self.content = content
        self.plan = plan.map { Self.planCard($0, planAt: planAt) }
        changes = deviations.map { Self.change($0, plan: plan, nameOf: nameOf, units: units) }
        self.recommendations = Self.sorted(recommendations)
        if let linkStatus, let activity {
            let summary = SessionText.garminSummary(
                sport: activity.sport, distanceM: activity.distanceM, durationS: activity.durationS,
                avgHrBpm: activity.avgHrBpm, unit: units.distance)
            let status =
                switch linkStatus.value {
                case .confirmed?: "Confirmed"
                case .suggested?: "Suggested"
                case nil: linkStatus.rawValue
                }
            garmin = Garmin(
                activityId: activity.id, status: status, isSuggested: linkStatus == .known(.suggested),
                summary: summary.line.isEmpty ? summary.sport : "\(summary.sport) · \(summary.line)",
                content: GarminDetailContent(
                    activity: activity, samples: samples, distanceUnit: units.distance, paceUnit: units.pace))
        } else {
            garmin = nil
        }
        notes = Self.fields(session)
        let text = jsTrim(session.notes ?? "")
        generalNotes = text.isEmpty ? nil : text
        timezoneNote = "Times shown in \(timezone)."
    }

    static func names(_ exercises: [PlanExercise]) -> (UUID) -> String {
        let names = Dictionary(exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return { names[$0] ?? "Unknown exercise" }
    }

    private static func planCard(_ plan: PlanNow, planAt: PlanAt?) -> PlanCard {
        var text = "The plan as it was for this session is not available."
        if let planAt {
            text = "Plan as of revision \(planAt.workout.revision)"
            if planAt.source == .known(.snapshot) { text += " — the plan has changed since this session" }
        }
        return PlanCard(text: text, planId: plan.id, templateId: plan.templateId)
    }

    private static func change(
        _ deviation: Deviation, plan: PlanNow?, nameOf: (UUID) -> String, units: Units
    ) -> Change {
        let exercise = plan?.plannedExercises.first { planned in
            planned.id == deviation.plannedExerciseId
                || planned.plannedSets.contains { $0.id == deviation.plannedSetId }
        }
        let target = exercise.map { planned in
            let index = planned.plannedSets.firstIndex { $0.id == deviation.plannedSetId }
            return nameOf(planned.exerciseId) + (index.map { " · set \($0 + 1)" } ?? "")
        }
        let reason = deviation.reason
        // A change to a cardio step has words of its own.
        let step = SessionText.describeStepChange(
            deviation.details, distanceUnit: units.distance, paceUnit: units.pace.forSport(plan?.sport?.rawValue), sport: plan?.sport?.rawValue)
        return Change(
            id: deviation.id, label: step ?? SessionText.deviationLabel(deviation.kind), target: target,
            reason: reason?.isEmpty == false ? reason : nil)
    }

    /// Important, caution, info, then unknown ones; within one, by date with undated last.
    private static func sorted(_ recommendations: [Recommendation]) -> [Note] {
        func rank(_ severity: ServerValue<Severity>) -> Int {
            switch severity.value {
            case .important?: 2
            case .caution?: 1
            case .info?: 0
            case nil: -1
            }
        }
        return recommendations.enumerated()
            .sorted { first, second in
                let a = first.element
                let b = second.element
                if rank(a.severity) != rank(b.severity) { return rank(a.severity) > rank(b.severity) }
                let dates = (a.date?.description ?? "9999-99-99", b.date?.description ?? "9999-99-99")
                if dates.0 != dates.1 { return dates.0 < dates.1 }
                return first.offset < second.offset
            }
            .map { _, item in
                let label =
                    switch item.severity.value {
                    case .info?: "Info"
                    case .caution?: "Caution"
                    case .important?: "Important"
                    case nil: item.severity.rawValue
                    }
                return Note(
                    id: item.id, severity: item.severity, label: label,
                    date: item.date.map { DateText.formatCalendarDate($0.description) }, title: item.title,
                    body: item.body)
            }
    }

    private static func fields(_ session: SessionInfo) -> [Field] {
        let all: [(String, String?)] = [
            ("Feeling", session.feeling.map(SessionText.feeling)),
            ("Fatigue", session.fatigue.map(SessionText.fatigue)),
            ("Session RPE", session.perceivedEffortRpe.map(JSNumber.string)),
            ("Pain", session.painLevel.map(SessionText.pain)),
        ]
        return all.compactMap { label, value in value.map { Field(label: label, value: $0) } }
    }
}

/// The strength part: the summary, the exercises as done and the volume table.
public struct FinishedStrength: Sendable, Equatable {
    public struct SetRow: Sendable, Equatable {
        public enum State: Sendable, Equatable {
            case done, extra, removed, open
            /// A status this build does not know, with its own name.
            case unknown(String)
        }

        /// The planned target; nil when the set was not planned.
        public let planned: String?
        public let actual: String?
        public let state: State
        public let reason: String?
        /// "(extra)".
        public let tag: String?
        /// As big numbers; nil when nothing was logged.
        public var cell: SetCell?
        /// "45 kg × 8" and "RPE 8".
        public var plannedLines: [String] = []
        public var actualLines: [String] = []

        /// What the Actual column says when nothing was logged.
        public var missingActual: String {
            switch state {
            case .open: "Not logged"
            case .unknown(let status): status
            default: SessionText.missing
            }
        }
    }

    public struct Exercise: Sendable, Equatable, Identifiable {
        public let id: String
        public let exerciseId: UUID
        /// False for an exercise the answer does not describe, which has no page to open.
        public let canOpen: Bool
        public let name: String
        public let tags: [String]
        public let summary: String
        /// "Replaces X" or "Not in the plan".
        public let note: String?
        public let exerciseNote: String?
        public let rows: [SetRow]
        public let showsActual: Bool
        public let showsPlanned: Bool
        public let supersetLabel: String?
        public let done: Int
        public let total: Int
        public let isRemoved: Bool
        /// A new record in this workout.
        public var hasRecord = false

        public var initials: String { SessionText.exerciseInitials(name) }
        public var progress: String { "\(done)/\(total)" }
        public var isDone: Bool { !isRemoved && total > 0 && done >= total }
    }

    /// One exercise, or the members of a superset: they open together.
    public struct Unit: Sendable, Equatable, Identifiable {
        public let id: String
        /// "A" of a superset.
        public let letter: String?
        public let exercises: [Exercise]
    }

    public struct VolumeRow: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let name: String
        public let figures: VolumeFigures
    }

    public let stats: [DoneStat]
    /// Sets per muscle, calculated by the server.
    public let muscles: MuscleSummary
    public let emptyText: String?
    public let units: [Unit]
    public let volume: [VolumeRow]
    public let volumeTotal: VolumeFigures
    /// Set when there is nothing in the volume table.
    public let volumeEmptyText: String?
    /// Active time, exercises, sets, volume.
    public let figures: [LabelledValue]
    public let insights: StrengthInsights

    init(_ view: FinishedStrengthView) {
        let weight = view.units.weight
        let isGarmin = view.session.source == .known(.garmin)
        let totals =
            isGarmin
            ? SessionText.garminStrengthStats(activeDurationS: view.session.activeDurationS)
            : SessionText.finishedStrengthStats(view.sets, activeDurationS: view.session.activeDurationS, unit: weight)
        stats = SessionText.strengthDoneStats(totals, fromGarmin: isGarmin)
        muscles = MuscleSummary(view.muscles)

        let built = Self.exercises(view, isGarmin: isGarmin)
        emptyText = built.emptyText
        let best = Set((view.newRecords ?? []).map(\.exerciseId))
        let exercises = built.exercises.map { exercise in
            var exercise = exercise
            exercise.hasRecord = best.contains(exercise.exerciseId)
            return exercise
        }
        units = Self.units(exercises)
        let planned = exercises.reduce(0) { $0 + $1.total }
        let done = exercises.reduce(0) { $0 + $1.done }
        var figures: [LabelledValue] = []
        if let active = view.session.activeDurationS {
            figures.append(LabelledValue(value: HomeText.hoursMinutes(Double(active)), label: "active time"))
        }
        if let totals = view.totals {
            figures.append(
                LabelledValue(
                    value: "\(totals.exercisesDone)", label: totals.exercisesDone == 1 ? "exercise" : "exercises"))
            figures.append(LabelledValue(value: "\(done)", unit: planned > done ? "/ \(planned)" : nil, label: "sets"))
            if let volume = totals.volumeKg {
                figures.append(StepItem.split(UnitFormat.formatVolume(volume, weight), label: "volume"))
            }
        }
        self.figures = figures
        insights = StrengthInsights(view, now: Date())

        let nameOf = FinishedWorkout.names(view.exercises)
        let table = SessionText.volumeByExercise(view.sets, unit: weight)
        volume = table.rows.map { VolumeRow(id: $0.exerciseId, name: nameOf($0.exerciseId), figures: $0.figures) }
        volumeTotal = table.total
        volumeEmptyText =
            table.rows.isEmpty
            ? isGarmin ? "Recorded on Garmin — no sets logged, so no volume." : "No sets were logged."
            : nil
    }

    static func units(_ exercises: [Exercise]) -> [Unit] {
        var units: [Unit] = []
        for exercise in exercises {
            let letter = exercise.supersetLabel.map(SessionText.supersetLetter)
            if let letter, let last = units.last, last.letter == letter {
                units[units.count - 1] = Unit(id: last.id, letter: letter, exercises: last.exercises + [exercise])
            } else {
                units.append(Unit(id: exercise.id, letter: letter, exercises: [exercise]))
            }
        }
        return units
    }

    /// From the comparison with the plan, else from the plan of a Garmin session, else from the logged sets.
    private static func exercises(
        _ view: FinishedStrengthView, isGarmin: Bool
    ) -> (exercises: [Exercise], emptyText: String?) {
        let weight = view.units.weight
        let known = Dictionary(view.exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let nameOf = FinishedWorkout.names(view.exercises)
        let blocks = view.blocks.sorted { $0.position < $1.position }
        let notes = Dictionary(
            blocks.map { ($0.id.wire, $0.notes) }, uniquingKeysWith: { first, _ in first })
        let supersets = SessionText.supersetLabels(
            blocks.map { (key: $0.id.wire, position: $0.position, superset: $0.supersetId) })

        func exercise(
            _ key: String, _ id: UUID, rows: [SetRow], summary: String, note: String? = nil,
            showsActual: Bool = true, showsPlanned: Bool = true, superset: Bool = true, isRemoved: Bool = false
        ) -> Exercise {
            let info = known[id]
            let category = info.map { ExerciseText.label($0.category) }
            let done = rows.filter { $0.actual != nil }.count
            let planned = rows.filter { $0.planned != nil && $0.state != .removed }.count
            return Exercise(
                id: key, exerciseId: id, canOpen: info != nil, name: nameOf(id),
                tags: [category, info?.equipment].compactMap { $0 }.filter { !$0.isEmpty }
                    .map(SessionText.capitalizedWords),
                summary: summary, note: note,
                exerciseNote: notes[key].flatMap { $0 }.flatMap { jsTrim($0).isEmpty ? nil : $0 },
                rows: rows, showsActual: showsActual, showsPlanned: showsPlanned,
                supersetLabel: superset ? supersets[key] : nil, done: done, total: max(planned, done),
                isRemoved: isRemoved)
        }

        func logged(_ reps: Int, _ weightKg: Double?, _ rpe: Double?) -> String {
            SessionText.loggedSet(reps: reps, weightKg: weightKg, rpe: rpe, unit: weight)
        }
        // A set without a weight was done with body weight.
        func cell(_ reps: Int?, _ weightKg: Double?, _ rpe: Double?, max: Int? = nil) -> SetCell {
            SetCell(reps: reps, repsMax: max, weightKg: weightKg, rpe: rpe, unit: weight, isBodyWeight: true)
        }

        if let comparison = view.comparison {
            let list = comparison.cards.map { card -> Exercise in
                let key = card.key.lowercased()
                let summary = SessionText.doneExerciseSummary(
                    card.rows.map { row in
                        DoneSet(
                            logged: row.actual.map { DoneSet.Logged(reps: $0.reps, weightKg: $0.weightKg) },
                            isPlanned: row.planned != nil, isRemoved: row.status == .known(.removed))
                    }, unit: weight)
                if !card.planned {
                    let rows = card.rows.map { row in
                        SetRow(
                            planned: nil, actual: row.actual.map { logged($0.reps, $0.weightKg, $0.rpe) },
                            state: .extra, reason: nil, tag: nil,
                            cell: row.actual.map { cell($0.reps, $0.weightKg, $0.rpe) },
                            actualLines: row.actual.map { cell($0.reps, $0.weightKg, $0.rpe).lines } ?? [])
                    }
                    return exercise(
                        key, card.exerciseId, rows: rows, summary: summary,
                        note: card.replaces.map { "Replaces \(nameOf($0))" } ?? "Not in the plan",
                        showsPlanned: false)
                }
                let rows = card.rows.map { row -> SetRow in
                    let state: SetRow.State =
                        switch row.status.value {
                        case .done?: .done
                        case .extra?: .extra
                        case .removed?: .removed
                        case .notLogged?: .open
                        case nil: .unknown(row.status.rawValue)
                        }
                    return SetRow(
                        planned: row.planned.map {
                            SessionText.setSummary(
                                reps: $0.reps, repsMax: $0.repsMax, weightKg: $0.weightKg, rpe: $0.rpe,
                                unit: weight)
                        },
                        actual: row.actual.map { logged($0.reps, $0.weightKg, $0.rpe) }, state: state,
                        reason: row.reason, tag: state == .extra ? "(extra)" : nil,
                        cell: state == .removed
                            ? SetCell(reps: nil, weight: nil, effort: nil, isRemoved: true)
                            : row.actual.map { cell($0.reps, $0.weightKg, $0.rpe) },
                        plannedLines: row.planned.map {
                            cell($0.reps, $0.weightKg, $0.rpe, max: $0.repsMax).lines
                        } ?? [],
                        actualLines: row.actual.map { cell($0.reps, $0.weightKg, $0.rpe).lines } ?? [])
                }
                guard card.removed else { return exercise(key, card.exerciseId, rows: rows, summary: summary) }
                let replacedWith = card.replacedBy.map { known[$0]?.name ?? "another exercise" }
                return exercise(
                    key, card.exerciseId, rows: rows,
                    summary: SessionText.removedStatus(
                        replacedWith: replacedWith, reason: card.removedReason,
                        loggedCount: rows.filter { $0.actual != nil }.count),
                    isRemoved: true)
            }
            return (list, list.isEmpty ? "No sets were logged." : nil)
        }

        if isGarmin, let planAt = view.planAt {
            let list = planAt.workout.exercises.map { planned in
                let rows = planned.sets.map { set in
                    SetRow(
                        planned: SessionText.setSummary(
                            reps: set.reps, repsMax: set.repsMax, weightKg: set.weightKg, rpe: set.rpe,
                            unit: weight),
                        actual: nil, state: .open, reason: nil, tag: nil,
                        plannedLines: cell(set.reps, set.weightKg, set.rpe, max: set.repsMax).lines)
                }
                let summary = SessionText.doneExerciseSummary(
                    planned.sets.map { _ in DoneSet(logged: nil, isPlanned: true, isRemoved: false) }, unit: weight)
                return exercise(
                    planned.id.wire, planned.exerciseId, rows: rows, summary: summary, showsActual: false,
                    superset: false)
            }
            return (list, "Recorded on Garmin — no sets logged.")
        }

        // One entry per block, so an exercise done twice is listed twice; sets of no block trail.
        var groups: [(key: String, exerciseId: UUID, sets: [LoggedSet])] = blocks.map { block in
            (block.id.wire, block.exerciseId, view.sets.filter { $0.sessionExerciseId == block.id })
        }.filter { !$0.sets.isEmpty }
        let blockIds = Set(blocks.map(\.id))
        let loose = view.sets.filter { !blockIds.contains($0.sessionExerciseId) }
        var seen: Set<UUID> = []
        for set in loose where seen.insert(set.exerciseId).inserted {
            groups.append(
                ("loose-\(set.exerciseId.wire)", set.exerciseId, loose.filter { $0.exerciseId == set.exerciseId }))
        }
        let list = groups.map { group in
            exercise(
                group.key, group.exerciseId,
                rows: group.sets.map { set in
                    SetRow(
                        planned: nil, actual: logged(set.reps, set.weightKg, set.rpe), state: .done, reason: nil,
                        tag: nil, cell: cell(set.reps, set.weightKg, set.rpe),
                        actualLines: cell(set.reps, set.weightKg, set.rpe).lines)
                },
                summary: SessionText.doneExerciseSummary(
                    group.sets.map { set in
                        DoneSet(
                            logged: DoneSet.Logged(reps: set.reps, weightKg: set.weightKg), isPlanned: false,
                            isRemoved: false)
                    }, unit: weight),
                showsPlanned: false)
        }
        let empty = isGarmin ? "Recorded on Garmin — no sets logged." : "No sets were logged."
        return (list, list.isEmpty ? empty : nil)
    }
}

/// The cardio part: plan against actual, the chart, the reps, the steps, the results and Insights.
public struct FinishedCardio: Sendable, Equatable {
    public struct Rep: Sendable, Equatable, Identifiable {
        /// The lap's index.
        public let id: Int
        public let number: Int
        /// Of the fastest rep's bar, 0 to 1; 0 draws none.
        public let bar: Double
        public let pace: String
        public let heartRate: String
        /// Outside the target pace.
        public let isMiss: Bool
        /// "4 s slow"; nil on target.
        public let missText: String?
        /// "4:50–5:00".
        public let target: String?
    }

    public struct RepTable: Sendable, Equatable {
        /// "target 3:00–3:10 /km · Garmin laps".
        public let aside: String
        public let reps: [Rep]
        public let footnote: String
    }

    public enum Reps: Sendable, Equatable {
        /// Why there is no table.
        case message(String)
        case table(RepTable)
    }

    /// Entered by hand.
    public struct Results: Sendable, Equatable {
        public let rows: [FinishedWorkout.Field]
        public let notes: String?
    }

    /// The steps as done over their chart, with the server's Garmin pace line.
    public struct Structure: Sendable, Equatable {
        public let layout: StructureChart.Layout
        public let labels: StructureChart.AxisLabels
        /// What the bars and the line are.
        public let aside: String
        /// In the layout's box; empty without a line.
        public let line: [StructureChart.Point]
        /// What a held finger reads: the step of each bar.
        public let readings: [String]
        public let paceUnit: PaceUnit
        /// The line in words; nil without one.
        public let lineLabel: String?
        /// Why there is no line.
        public let flag: String?
    }

    public struct Steps: Sendable, Equatable {
        public let tree: [StepNode]
        public let distanceUnit: DistanceUnit
        public let paceUnit: PaceUnit
    }

    public let sport: String?
    /// Distance, time and average heart rate against the plan.
    public let summary: [DoneStat]
    /// Where the actual values came from; nil without any.
    public let summaryCaption: String?
    /// Nil without steps.
    public let structure: Structure?
    /// Nil without the plan as it was, unless the steps were edited.
    public let steps: Steps?
    /// Nil when the plan has no reps.
    public let reps: Reps?
    /// Nil when none were entered.
    public let results: Results?
    public let insights: [FinishedWorkout.Field]
    /// Time, distance, pace, heart rate: only what is known.
    public let figures: [LabelledValue]
    public let graphs: CardioInsights
    public let paceUnit: PaceUnit
    /// The steps as they are shown; empty without a plan.
    public let items: [StepItem]

    init(_ view: FinishedCardioView) {
        let sport = view.plan?.sport?.rawValue
        self.sport = sport
        let unit = UnitFormat.displayDistanceUnit(sport: sport, view.units.distance)
        // The plan's own figures, also when the steps were edited during the session.
        let planned = view.planAt.map {
            CardioPlan.totals(
                Self.cardioSteps($0.workout.steps), plannedDurationS: $0.workout.plannedDurationS,
                distanceUnit: unit, sport: sport)
        }
        let done = SessionText.completedCardioStats(
            sport: sport, actuals: view.actuals,
            planDistance: planned.flatMap { $0.distance == CardioPlan.missing ? nil : $0.distance },
            planDuration: planned.flatMap { $0.duration == CardioPlan.missing ? nil : $0.duration },
            distanceUnit: view.units.distance)
        summary = done.stats
        var figures: [LabelledValue] = []
        if let time = view.actuals.time {
            figures.append(
                LabelledValue(
                    value: time.value < 3600 ? DurationText.format(seconds: JSNumber.round(time.value)) : HomeText.hoursMinutes(time.value),
                    label: "time"))
        }
        if let distance = view.actuals.distance {
            figures.append(
                StepItem.split(
                    UnitFormat.formatSportDistance(distance.value, sport: sport, view.units.distance), label: "distance"))
        }
        if let pace = view.actuals.pace {
            figures.append(
                LabelledValue(value: DurationText.format(seconds: JSNumber.round(pace.seconds)), unit: "/\(pace.per)", label: "pace"))
        }
        if let hr = view.actuals.hr {
            figures.append(LabelledValue(value: JSNumber.string(JSNumber.round(hr.value)), unit: "bpm", label: "heart rate"))
        }
        self.figures = figures
        graphs = CardioInsights(view, now: Date())
        paceUnit = view.units.pace.forSport(sport)
        summaryCaption = done.caption

        let names = Dictionary(view.exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let doneSteps = Self.cardioSteps(view.doneSteps.steps)
        let tree = CardioPlan.tree(doneSteps, names: names)
        structure = Self.structure(
            view, intervals: CardioPlan.intervals(doneSteps, names: names),
            labels: StructureChart.axisLabels(tree, unit: unit, sport: sport))
        items =
            view.planAt != nil || view.doneSteps.edited
            ? CardioPlan.items(tree, sport: sport, distanceUnit: unit, paceUnit: view.units.pace.forSport(sport)) : []
        steps =
            view.planAt != nil || view.doneSteps.edited
            ? Steps(tree: tree, distanceUnit: unit, paceUnit: view.units.pace.forSport(sport)) : nil

        reps = Self.reps(view.reps, paceUnit: view.units.pace.forSport(sport))
        results = view.results.map {
            Self.results($0, sport: sport, distanceUnit: view.units.distance, paceUnit: view.units.pace)
        }
        let values = SessionText.cardioInsightStats(
            sport: sport, actuals: view.actuals, distanceUnit: view.units.distance)
        insights = [
            FinishedWorkout.Field(label: "Distance", value: values.distance),
            FinishedWorkout.Field(label: "Duration", value: values.duration),
            FinishedWorkout.Field(label: "Calc. pace", value: values.pace),
        ]
    }

    /// The session's steps in the shape of a plan's. An added step's id is not a UUID, so it gets one here.
    private static func cardioSteps(_ steps: [SessionStep]) -> [CardioStep] {
        var ids: [String: UUID] = [:]
        func uuid(_ id: String) -> UUID {
            if let known = ids[id] { return known }
            let new = UUID(uuidString: id) ?? UUID()
            ids[id] = new
            return new
        }
        // Steps without a position are already in order.
        return steps.enumerated().map { index, step in
            CardioStep(
                id: uuid(step.id), parentStepId: step.parentStepId.map(uuid), position: step.position ?? index,
                stepType: step.stepType, repeatCount: step.repeatCount, durationS: step.durationS,
                distanceM: step.distanceM, notes: step.notes, targets: step.targets, exerciseId: step.exerciseId)
        }
    }

    private static func structure(
        _ view: FinishedCardioView, intervals: [Interval], labels: StructureChart.AxisLabels
    ) -> Structure? {
        if intervals.isEmpty { return nil }
        let edited = view.doneSteps.edited
        // Edited steps carry their own times, so the plan's total is only for an unedited session.
        let layout = StructureChart.layout(
            intervals.map(StructureChart.Step.init), height: 104,
            plannedTotalS: edited ? nil : view.planAt?.workout.plannedDurationS.map(Double.init))
        var line = StructureChart.linePoints(view.paceLine ?? [], in: layout)
        if line.count < 2 { line = [] }
        var aside = edited ? "bars = your steps" : "bars = plan"
        if !line.isEmpty { aside += " · line = Garmin pace" }
        // A ride has no pace, so nothing to explain.
        let flag: String? =
            switch view.plan?.sport?.rawValue == "bike" ? nil : view.paceFlag?.value {
            case .notConfirmed?: "Garmin activity match not confirmed yet"
            case .notLinked?: "Not linked to a Garmin activity"
            case .noSamples?: "No Garmin pace samples for this activity"
            case nil: nil
            }
        let sport = view.plan?.sport?.rawValue
        let paceUnit = view.units.pace.forSport(sport)
        return Structure(
            layout: layout, labels: labels, aside: aside, line: line,
            readings: StructureChart.readings(
                intervals.map(StructureChart.Step.init), sport: sport,
                unit: UnitFormat.displayDistanceUnit(sport: sport, view.units.distance), paceUnit: paceUnit),
            paceUnit: paceUnit,
            lineLabel: line.isEmpty ? nil : "Line: Garmin pace, higher is faster.", flag: flag)
    }

    private static func reps(_ result: RepsResult, paceUnit: PaceUnit) -> Reps? {
        switch result {
        case .nothing: return nil
        case .notRead: return .message("Garmin laps not imported yet")
        case .noMatch: return .message("Laps don't line up with the plan, so reps aren't shown")
        case .unknown: return .message("This version of the app can't show these reps")
        case .matched(let matched):
            let target = matched.targetLabel.map {
                "target \(UnitFormat.paceToInput($0.low, paceUnit))–\(UnitFormat.paceToInput($0.high, paceUnit)) /\(paceUnit.rawValue)"
            }
            let judged = matched.reps.filter { $0.miss != nil }
            let onTarget = judged.filter { $0.miss == false }.count
            var footnote =
                judged.isEmpty ? "" : "\(onTarget) of \(judged.count) reps within the target pace. "
            let how =
                switch matched.how.value {
                case .intensity?: " by their Garmin intensity"
                case .order?: " by order"
                case nil: ""
                }
            footnote += "Laps are matched to the plan's work steps\(how)."
            let reps = matched.reps.map { rep in
                Rep(
                    id: rep.lapIndex, number: rep.n,
                    bar: SessionText.repBarPercent(pace: rep.paceSPerKm, fastest: matched.fastestPace) / 100,
                    pace: rep.paceSPerKm.map { UnitFormat.paceToInput($0, paceUnit) } ?? SessionText.missing,
                    heartRate: rep.hrBpm.map { JSNumber.string(JSNumber.round($0)) } ?? SessionText.missing,
                    isMiss: rep.miss == true, missText: Self.missText(rep, paceUnit: paceUnit),
                    target: (rep.target ?? matched.targetLabel).map {
                        StepItem.target(
                            PlanTarget(metric: .paceSPerKm, low: $0.low, high: $0.high), paceUnit: paceUnit).value
                    })
            }
            let aside = [target, "Garmin laps"].compactMap { $0 }.joined(separator: " · ")
            return .table(RepTable(aside: aside, reps: reps, footnote: footnote))
        }
    }

    private static func missText(_ rep: RepsResult.Rep, paceUnit: PaceUnit) -> String? {
        guard rep.miss == true, let pace = rep.paceSPerKm, let target = rep.target else { return nil }
        let off = pace > target.high ? pace - target.high : target.low - pace
        let seconds = max(1, Int((off * paceUnit.metres / 1000).rounded()))
        return "\(seconds) s \(pace > target.high ? "slow" : "fast")"
    }

    private static func results(
        _ results: CardioResults, sport: String?, distanceUnit: DistanceUnit, paceUnit: PaceUnit
    ) -> Results {
        let pace = SessionText.derivedPace(
            sport: sport, distanceM: results.distanceM, durationS: results.durationS.map(Double.init),
            paceUnit: paceUnit)
        let all: [(String, String?)] = [
            ("Duration", results.durationS.map { DurationText.format(seconds: Double($0)) }),
            (
                "Distance",
                results.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, distanceUnit) }
            ),
            ("Pace (calculated)", pace.map { SessionText.paceText($0.seconds, per: $0.per) }),
            ("Avg HR", results.avgHrBpm.map { "\($0) bpm" }),
            ("Max HR", results.maxHrBpm.map { "\($0) bpm" }),
            ("Avg power", results.avgPowerW.map { "\($0) W" }),
            ("Avg cadence", results.avgCadence.map(String.init)),
            ("Elevation gain", results.elevationGainM.map { "\(JSNumber.string($0)) m" }),
        ]
        let text = results.notes
        return Results(
            rows: all.compactMap { label, value in value.map { FinishedWorkout.Field(label: label, value: $0) } },
            notes: text?.isEmpty == false ? text : nil)
    }
}
