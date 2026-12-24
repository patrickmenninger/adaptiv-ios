import Foundation

// What Home shows, derived from the views so that the screens only lay it out.

/// The date line, the greeting and the initial.
public struct HomeHeaderSummary: Sendable, Equatable {
    public let date: String
    public let title: String
    /// Nil without a name.
    public let initial: String?

    public init(_ view: HomeViewData, now: Date) {
        date = HomeText.headerDate(view.today)
        let greeting = HomeText.greeting(timeZone: view.timezone, now: now) ?? "Hello"
        let name = view.displayName ?? ""
        title = name.isEmpty ? greeting : "\(greeting), \(name)"
        initial = jsTrim(name).first.map { String($0).uppercased() }
    }
}

/// The recovery card with last night's values. A missing value stays nil, never zero.
public enum RecoverySummary: Sendable, Equatable {
    public enum Destination: Sendable, Equatable {
        case recovery, integrations
    }

    public struct Reading: Sendable, Equatable {
        /// "Night of Dec 21" when the night is not today's.
        public let olderNight: String?
        public let score: String?
        /// 0...1 of the arc.
        public let scoreFraction: Double?
        public let qualifier: String?
        public let asleep: String?
        /// Calculated by the app against the previous 7 nights.
        public let delta: String?
        public let deltaIsUp: Bool
        public let hrv: String?
        /// Under Garmin's balanced range.
        public let hrvIsLow: Bool
        public let restingHeartRate: String?
        /// Names Garmin's values as Garmin's and the comparison as calculated.
        public let accessibilityLabel: String
    }

    /// A message instead of values, and where a tap leads (nil: nowhere).
    case message(String, Destination?)
    case reading(Reading)

    public init(_ view: HomeViewData) {
        switch view.recovery {
        case .noData:
            self = .message("Connect Garmin in Integrations to see sleep and recovery.", .integrations)
        case .stale(let card):
            self = .message(
                "Recent Garmin data not available yet. Last data: \(HomeText.recoveryDay(card.lastDataDate)).",
                .recovery)
        case .ok(let card):
            self = .reading(Self.reading(card, night: view.night, today: view.today))
        case .unrecognized, nil:
            self = .message("Could not load recovery data.", nil)
        }
    }

    private static func reading(_ card: RecoveryReading, night: HomeNight?, today: CalendarDate) -> Reading {
        let score = card.sleepScore.map { JSNumber.string(JSNumber.round($0.value)) }
        let qualifier = card.sleepScore?.qualifier.flatMap { word -> String? in
            word.isEmpty ? nil : word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }
        let asleep = (night?.sleep?.totalS ?? card.sleepDurationS).map(HomeText.hoursMinutes)
        let deltaS = night?.sleep?.deltaS
        let delta = deltaS.map(HomeText.deltaSeconds)
        let hrvMs = (night?.series.hrv.last ?? nil) ?? card.hrvMs
        let hrv = hrvMs.map { JSNumber.string(JSNumber.round($0)) }
        let hrvIsLow = hrvMs.flatMap { value in night?.hrvBaseline.map { value < $0.low } } ?? false
        let rhr = (night?.series.rhr.last ?? nil).map { JSNumber.string(JSNumber.round($0)) }

        var spoken: [String] = []
        if let score {
            spoken.append("Garmin sleep score \(score) out of 100\(qualifier.map { ", \($0)" } ?? "")")
        } else {
            spoken.append("Garmin sleep score: no data")
        }
        spoken.append(asleep.map { "\($0) asleep (Garmin)" } ?? "time asleep: no data")
        spoken.append(hrv.map { "HRV \($0) ms\(hrvIsLow ? ", low" : "") (Garmin)" } ?? "HRV: no data")
        spoken.append(rhr.map { "resting heart rate \($0) bpm (Garmin)" } ?? "resting heart rate: no data")
        if let delta { spoken.append("\(delta) compared with your previous 7 nights (calculated)") }

        return Reading(
            olderNight: card.wakeDate == today ? nil : "Night of \(HomeText.recoveryDay(card.wakeDate))",
            score: score,
            scoreFraction: HomeText.gaugeFraction(card.sleepScore.map { JSNumber.round($0.value) }),
            qualifier: qualifier,
            asleep: asleep,
            delta: delta,
            deltaIsUp: (deltaS ?? 0) > 0,
            hrv: hrv,
            hrvIsLow: hrvIsLow,
            restingHeartRate: rhr,
            accessibilityLabel: spoken.joined(separator: ". ") + ". Open recovery.")
    }
}

/// One of today's workouts.
public struct TodayRowSummary: Sendable, Equatable, Identifiable {
    public enum Tone: Sendable, Equatable {
        case good, accent, muted
    }

    public struct StripPart: Sendable, Equatable {
        public let seconds: Double
        public let opacity: Double
    }

    public struct Progress: Sendable, Equatable {
        public let fraction: Double
        /// "2 of 6 done".
        public let text: String
    }

    public let id: UUID
    /// The session, when the workout has one: the row then opens it.
    public let sessionId: UUID?
    /// "strength" or the cardio sport.
    public let type: String
    public let time: Time12?
    public let title: String
    public let detail: String?
    public let isUnplanned: Bool
    public let planned: String?
    public let status: String
    public let tone: Tone
    /// Set only while the session runs, for the live timer.
    public let startedAt: Date?
    public let isLive: Bool
    public let progress: Progress?
    public let strip: [StripPart]?
    /// "info", "caution" or "important" when there are coach notes.
    public let noteSeverity: String?
    public let accessibilityLabel: String

    public init(_ workout: HomeWorkout, distanceUnit: DistanceUnit, timeZone: String) {
        id = workout.id
        sessionId = workout.sessionId
        let kind = workout.kind.rawValue
        type = kind == "strength" ? "strength" : workout.sport?.rawValue ?? "other"
        time = TimeFormat.splitTime12(workout.scheduledTime)
        title = workout.title
        let live = workout.status.value == .inProgress
        isLive = live
        let plannedText = HomeText.plannedMinutes(workout.plannedDurationS)
        let names = kind == "strength" ? HomeText.exerciseNames(workout.exerciseNames) : nil
        // The duration has its own place on the right.
        let meta = HomeText.workoutMetaParts(
            kind: kind, sport: workout.sport?.rawValue, plannedDurationS: workout.plannedDurationS,
            exerciseCount: workout.exerciseCount, plannedDistanceM: workout.plannedDistanceM, unit: distanceUnit
        ).filter { live || $0 != plannedText }
        let detailText = names ?? meta.joined(separator: " · ")
        detail = workout.detail ?? (detailText.isEmpty ? nil : detailText)
        isUnplanned = workout.adhoc
        planned = plannedText
        status = HomeText.statusLabel(workout.status.rawValue, replaced: workout.replaced)
        tone = workout.status.value == .completed ? .good : live ? .accent : .muted
        startedAt = live ? workout.startedAt?.date : nil

        if live, kind == "strength", let done = workout.exercisesDone, done.total > 0 {
            progress = Progress(
                fraction: min(Double(done.done) / Double(done.total), 1), text: "\(done.done) of \(done.total) done")
        } else {
            progress = nil
        }
        if !live, workout.status.value == .planned, kind == "cardio", let parts = workout.strip, !parts.isEmpty {
            strip = parts.map {
                StripPart(seconds: $0.seconds, opacity: HomeText.stripOpacity($0.kind.rawValue))
            }
        } else {
            strip = nil
        }
        noteSeverity = workout.note?.top.rawValue

        var spoken = [time?.text ?? "No time set"]
        var name = workout.title
        if let note = workout.note {
            name += " (\(HomeText.noteMarkLabel(count: note.count, top: note.top.rawValue)))"
        }
        spoken.append(name)
        if live {
            spoken.append("in progress")
            if let started = workout.startedAt,
                let clock = TimeFormat.formatInstantTime12(started.date, timeZone: timeZone)
            {
                spoken.append("started \(clock)")
            }
        }
        if let detail { spoken.append(detail) }
        if isUnplanned { spoken.append("Unplanned") }
        if !live, let plannedText { spoken.append(plannedText) }
        if !live { spoken.append(status) }
        if let progress { spoken.append(progress.text) }
        accessibilityLabel = spoken.joined(separator: ", ")
    }
}

/// "3 planned · 1 underway" and the rows.
public struct TodaySummary: Sendable, Equatable {
    public struct GeneralNote: Sendable, Equatable {
        public let severity: String
        public let label: String
    }

    public let countText: String
    /// "1 of 2 done"; nil without workouts.
    public let doneText: String?
    public let rows: [TodayRowSummary]
    /// The coach note that belongs to no single workout.
    public let generalNote: GeneralNote?
    public let hasActiveSession: Bool

    public init(_ view: HomeViewData) {
        let underway = view.underway ?? view.todays.filter { $0.status.value == .inProgress }.count
        countText = HomeText.todayCount(
            total: view.todays.count, unplanned: view.todays.filter(\.adhoc).count, underway: underway)
        let counted = view.todays.filter { !$0.replaced }
        let done = counted.filter { $0.status.value == .completed || $0.status.value == .incomplete }.count
        doneText = counted.isEmpty ? nil : "\(done) of \(counted.count) done"
        rows = view.todays.map {
            TodayRowSummary($0, distanceUnit: view.distanceUnit, timeZone: view.timezone)
        }
        generalNote = view.generalNote.map {
            GeneralNote(
                severity: $0.top.rawValue,
                label: "\(HomeText.noteMarkLabel(count: $0.count, top: $0.top.rawValue)) — open Coach")
        }
        hasActiveSession = view.activeSessionId != nil
    }
}

/// "This week": one row per sport and one for lifting.
public struct WeekSummary: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        /// "run", "swim", "bike" or "strength".
        public let id: String
        public let label: String
        public let value: String
        /// The quieter part after the value.
        public let detail: String
        /// 0...1 of the bar.
        public let ratio: Double
        public let accessibilityLabel: String
        /// Workouts.
        public let done: Int
        public let planned: Int
    }

    /// "21–27 Dec"; nil outside the calendar's years.
    public let range: String?
    public let rows: [Row]

    public init(_ view: HomeViewData) {
        if let week = try? CalendarMath.weekRange(view.today, weekStart: view.weekStart) {
            range = HomeText.weekRange(week.start, week.end)
        } else {
            range = nil
        }
        let unit = view.distanceUnit
        let strength = view.volume.strength
        rows = [
            Self.row("run", "Run", view.volume.run, planned: view.volumePlannedM?.run, unit: unit),
            Self.row("swim", "Swim", view.volume.swim, planned: view.volumePlannedM?.swim, unit: unit),
            Self.row("bike", "Bike", view.volume.bike, planned: view.volumePlannedM?.bike, unit: unit),
            Row(
                id: "strength", label: "Lifting", value: "\(strength.done)", detail: "/ \(strength.planned)",
                ratio: Self.ratio(Double(strength.done), Double(strength.planned)),
                accessibilityLabel: "Lifting: \(strength.done) of \(strength.planned) planned workouts done",
                done: strength.done, planned: strength.planned),
        ]
    }

    private static func ratio(_ done: Double, _ planned: Double) -> Double {
        planned == 0 ? 0 : min(done / planned, 1)
    }

    /// With a planned and a done distance the row reads "18.4 / 32 km"; otherwise "18.4 km 2/3".
    private static func row(
        _ sport: String, _ label: String, _ volume: WeekVolume.SportVolume, planned: Double?, unit: DistanceUnit
    ) -> Row {
        if let done = volume.distanceM, let planned {
            let pair = HomeText.distancePair(done: done, planned: planned, sport: sport, unit)
            return Row(
                id: sport, label: label, value: pair.done, detail: "/ \(pair.planned) \(pair.unit)",
                ratio: ratio(done, planned),
                accessibilityLabel:
                    "\(label): \(pair.done) of \(pair.planned) \(pair.unit) planned, \(volume.done) of \(volume.planned) workouts done",
                done: volume.done, planned: volume.planned)
        }
        let shown = HomeText.volumeDistance(volume.distanceM, sport: sport, unit).map { "\($0.value) \($0.unit)" }
        return Row(
            id: sport, label: label, value: shown ?? "—", detail: "\(volume.done)/\(volume.planned)",
            ratio: ratio(Double(volume.done), Double(volume.planned)),
            accessibilityLabel:
                "\(label): \(shown.map { "\($0), " } ?? "")\(volume.done) of \(volume.planned) planned done",
            done: volume.done, planned: volume.planned)
    }
}

/// The goal card, its phases and milestones.
public struct GoalSummary: Sendable, Equatable {
    public struct Milestone: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let name: String
        /// "7 Jan · Milestone".
        public let detail: String
        /// "Passed", "Today" or "12 days".
        public let remaining: String
        public let isPassed: Bool
        /// The first one still to come.
        public let isNext: Bool
    }

    public let id: UUID
    /// "Half Ironman · primary".
    public let caption: String
    public let name: String
    /// "Sun 28 Feb 2027 · 90 km"; nil with neither.
    public let subtitle: String?
    public let days: String?
    public let daysUnit: String
    public let phases: HomeGoal.Phases?
    public let milestones: [Milestone]
    /// "1 of 4 passed".
    public let passedText: String

    public init(_ goal: HomeGoal, today: CalendarDate) {
        id = goal.id
        caption = "\(HomeText.goalTypeLabel(goal.goalType.rawValue)) · \(goal.priority.rawValue)"
        name = goal.name
        let parts = [
            goal.targetDate.map { HomeText.dayMonth($0, withWeekday: true, currentYear: today.year) },
            goal.distanceLabel,
        ].compactMap { $0 }.filter { !$0.isEmpty }
        subtitle = parts.isEmpty ? nil : parts.joined(separator: " · ")
        let remaining = goal.progress.daysToTarget
        days = remaining.map { "\(abs($0))" }
        if let remaining {
            daysUnit =
                remaining >= 0 ? "day\(remaining == 1 ? "" : "s") to go" : "day\(remaining == -1 ? "" : "s") ago"
        } else {
            daysUnit = ""
        }
        phases = goal.phases.flatMap { $0.groups.isEmpty ? nil : $0 }
        let next = goal.milestones.first { $0.date >= today }?.id
        milestones = goal.milestones.map { milestone in
            let passed = milestone.date < today
            let count = HomeText.daysUntil(today, milestone.date)
            let kind = milestone.kind.rawValue
            return Milestone(
                id: milestone.id, name: milestone.name,
                detail: "\(HomeText.dayMonth(milestone.date)) · \(kind.prefix(1).uppercased() + kind.dropFirst())",
                remaining: passed ? "Passed" : count == 0 ? "Today" : "\(count) day\(count == 1 ? "" : "s")",
                isPassed: passed, isNext: milestone.id == next)
        }
        passedText = "\(goal.milestones.filter { $0.date < today }.count) of \(goal.milestones.count) passed"
    }
}
