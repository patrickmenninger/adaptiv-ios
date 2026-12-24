import Foundation

// What the Calendar shows, derived from its answer so that the screens only lay it out.

/// The line under the title, the arrows and the week's totals.
public struct CalendarHeaderSummary: Sendable, Equatable {
    /// The selected date, or the answer's while none is selected. Nil until one is known.
    public let date: CalendarDate?
    /// "21 – 27 December" or "December 2026"; nil until it can be said.
    public let title: String?
    /// Nil at the edge of the calendar's range, and while the date is unknown.
    public let previous: CalendarDate?
    public let next: CalendarDate?
    /// "2 h 22 done · 7 h 40 planned"; nil unless the whole week is loaded and something is known.
    public let totals: String?

    /// - Parameter weekStart: The last known one, for when no answer is shown.
    public init(_ selection: CalendarSelection, view: CalendarViewData?, weekStart: WeekStart? = nil) {
        let date = selection.date ?? view?.date
        self.date = date
        let neighbours = date.map { CalendarMath.neighbours(selection.mode, $0) }
        previous = neighbours?.prev
        next = neighbours?.next
        // The week start comes with the answer: until it is known, no week is named.
        let week = CalendarWeekSummary.days(of: date, weekStart: view?.weekStart ?? weekStart)
        switch selection.mode {
        case .month:
            title = date.map(CalendarText.monthTitle)
            totals = nil
        case .week:
            title = week.map { CalendarText.weekRange($0[0], $0[$0.count - 1]) }
            if let view, let week, week.allSatisfy({ CalendarDays.isDayLoaded(view, $0) }) {
                let byDate = CalendarDays.entriesByDate(view.entries)
                let text = CalendarText.weekTotals(
                    CalendarDays.weekTotals(week.flatMap { byDate[$0] ?? [] }, done: view.done))
                totals = text.isEmpty ? nil : text
            } else {
                totals = nil
            }
        }
    }
}

/// One entry of a day, in the week list or the day sheet.
public struct CalendarRow: Sendable, Equatable, Identifiable {
    public let id: String
    public let target: CalendarTarget
    /// "strength" or the cardio sport; nil for a goal date or milestone, which gets a flag.
    public let type: String?
    public let title: String
    public let meta: String
    /// Only for workouts.
    public let status: CalendarRowStatus?
    /// A planned workout not started yet: its symbol is quiet.
    public let isFaded: Bool
    /// Nil for a goal's date.
    public var mark: CalendarMarkState?
    public var time: Time12?
    /// "45 min": what it took, else what is planned.
    public var length: String?
    /// "18 sets".
    public var detail: String?

    /// The right end of a week's line: how long, or that it was skipped.
    public var trailing: String {
        mark == .skipped ? status?.text ?? "Skipped" : length ?? ""
    }

    public var accessibilityLabel: String {
        [title, meta, status?.text].compactMap { $0 }.joined(separator: ", ")
    }

    private static func length(_ done: Double?, _ planned: Int?) -> String? {
        guard let seconds = done ?? planned.map(Double.init), seconds >= 30 else { return nil }
        let minutes = Int(JSNumber.round(seconds / 60))
        return minutes < 60 ? "\(minutes) min" : HomeText.hoursMinutes(seconds)
    }

    /// - Parameter detailedMilestones: The week list also names a milestone's kind.
    static func rows(
        _ entries: [CalendarEntry], date: CalendarDate, today: CalendarDate, view: CalendarViewData,
        detailedMilestones: Bool
    ) -> [CalendarRow] {
        entries.enumerated().compactMap { index, entry in
            guard let target = CalendarDays.target(entry) else { return nil }
            let title = CalendarDays.title(entry)
            if let workout = entry.workout {
                let isDone = CalendarDays.isDone(workout, view.done)
                let planned: CalendarEntry.PlannedEntry? = if case .planned(let plan) = entry { plan } else { nil }
                return CalendarRow(
                    id: workout.id.uuidString.lowercased(), target: target, type: workout.type, title: title,
                    meta: CalendarDays.rowMeta(
                        workout, info: CalendarDays.doneInfo(workout, view.done), isDone: isDone,
                        unit: view.distanceUnit),
                    status: CalendarDays.rowStatus(workout, date: date, today: today, done: view.done),
                    isFaded: !isDone && workout.status == "planned",
                    mark: CalendarDays.marks([entry], date: date, today: today, done: view.done).first?.state,
                    time: planned.flatMap { TimeFormat.splitTime12($0.time) },
                    length: Self.length(CalendarDays.doneInfo(workout, view.done)?.durationS, planned?.durationS),
                    detail: planned?.detail)
            }
            let meta: String
            if case .milestone(let milestone) = entry {
                meta = detailedMilestones ? "Milestone · \(milestone.kind.rawValue)" : "Milestone"
            } else {
                meta = "Goal target date"
            }
            return CalendarRow(
                id: "goal-\(date)-\(index)", target: target, type: nil, title: title, meta: meta, status: nil,
                isFaded: false)
        }
    }
}

/// One day of the week list.
public struct CalendarWeekDay: Sendable, Equatable, Identifiable {
    public struct Entries: Sendable, Equatable {
        public let rows: [CalendarRow]
        /// No workout, and nothing this build cannot read.
        public let isRestDay: Bool
        /// Something is planned that this version of the app cannot show.
        public let hasUnsupported: Bool
        /// Activities of this day waiting for review.
        public let review: [GarminReviewViewData.Item]
    }

    public let date: CalendarDate
    /// "MON".
    public let weekday: String
    public let isToday: Bool
    /// Nil while the day is not loaded: it is drawn blank, never as a rest day.
    public let entries: Entries?

    public var id: CalendarDate { date }

    public var accessibilityLabel: String {
        CalendarText.monthDay(date) + (isToday ? ", today" : "")
    }
}

public struct CalendarWeekSummary: Sendable, Equatable {
    public let days: [CalendarWeekDay]

    /// The seven days of `date`'s week, or nil without a date or week start.
    static func days(of date: CalendarDate?, weekStart: WeekStart?) -> [CalendarDate]? {
        guard let date, let weekStart,
            let start = try? CalendarMath.weekRange(date, weekStart: weekStart).start
        else { return nil }
        let days = (0..<7).compactMap { try? CalendarMath.addDays(start, $0) }
        return days.count == 7 ? days : nil
    }

    public init?(
        date: CalendarDate, today: CalendarDate, view: CalendarViewData, review: [GarminReviewViewData.Item]
    ) {
        guard let week = Self.days(of: date, weekStart: view.weekStart) else { return nil }
        let byDate = CalendarDays.entriesByDate(view.entries)
        let reviewByDate = CalendarDays.reviewByDate(review)
        days = week.map { day in
            var entries: CalendarWeekDay.Entries?
            if CalendarDays.isDayLoaded(view, day) {
                let list = byDate[day] ?? []
                let unsupported = list.contains { if case .unrecognized = $0 { true } else { false } }
                entries = CalendarWeekDay.Entries(
                    rows: CalendarRow.rows(
                        list, date: day, today: today, view: view, detailedMilestones: true),
                    isRestDay: !unsupported && !list.contains { $0.workout != nil },
                    hasUnsupported: unsupported,
                    review: reviewByDate[day] ?? [])
            }
            return CalendarWeekDay(
                date: day, weekday: CalendarText.shortWeekday(day), isToday: day == today, entries: entries)
        }
    }
}

/// One cell of the month grid.
public struct CalendarCell: Sendable, Equatable, Identifiable {
    public let date: CalendarDate
    public let inMonth: Bool
    /// Nil while the day is not loaded: the cell is blank and cannot be opened.
    public let state: MonthCell?
    public let reviewCount: Int
    public let accessibilityLabel: String
    /// The day's workouts, for its ring.
    public let marks: [CalendarMark]

    public var id: CalendarDate { date }
}

public struct CalendarMonthSummary: Sendable, Equatable {
    /// "M", "T"... from the week start.
    public let headers: [String]
    public let weeks: [[CalendarCell]]

    public init?(
        date: CalendarDate, today: CalendarDate, view: CalendarViewData, review: [GarminReviewViewData.Item]
    ) {
        guard let grid = try? CalendarMath.monthGrid(date, weekStart: view.weekStart) else { return nil }
        let byDate = CalendarDays.entriesByDate(view.entries)
        let reviewByDate = CalendarDays.reviewByDate(review)
        let effort = Dictionary(
            (view.insights?.effort.days ?? []).map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
        headers = CalendarMath.weekdayHeaders(weekStart: view.weekStart, style: .narrow)
        weeks = grid.map { week in
            week.map { day in
                let inMonth = day.month == date.month && day.year == date.year
                guard CalendarDays.isDayLoaded(view, day) else {
                    return CalendarCell(
                        date: day, inMonth: inMonth, state: nil, reviewCount: 0,
                        accessibilityLabel: "\(CalendarText.longDate(day)), not loaded", marks: [])
                }
                let state = CalendarDays.monthCell(
                    date: day, today: today, entries: byDate[day] ?? [], effort: effort[day], done: view.done)
                let count = reviewByDate[day]?.count ?? 0
                let marks = CalendarDays.marks(byDate[day] ?? [], date: day, today: today, done: view.done)
                return CalendarCell(
                    date: day, inMonth: inMonth, state: state, reviewCount: count,
                    accessibilityLabel: [
                        CalendarText.longDate(day), day == today ? "today" : nil,
                        marks.isEmpty ? "nothing planned" : CalendarDays.spoken(marks),
                        count > 0 ? "\(count) Garmin \(count == 1 ? "activity" : "activities") to review" : nil,
                        state.hasGoal ? "goal date" : nil,
                    ].compactMap { $0 }.joined(separator: ", "), marks: marks)
            }
        }
    }
}

/// The 12-week grid with its two numbers. Calculated by the app's server from planned sessions.
public enum CalendarConsistencySummary: Sendable, Equatable {
    public struct Day: Sendable, Equatable {
        public let date: CalendarDate
        public let kind: ConsistencyCellKind
    }

    public struct Figures: Sendable, Equatable {
        /// One column per week.
        public let weeks: [[Day]]
        /// "87%", or a dash when nothing was due.
        public let percent: String
        /// "3 wk", with "+" when the streak may be longer.
        public let streak: String
        /// The whole grid in one sentence.
        public let accessibilityLabel: String
    }

    case loading
    /// The server could not read it.
    case unavailable
    case figures(Figures)

    /// - Parameter isCurrent: Whether the answer is the wanted one, not the one shown before.
    public init(view: CalendarViewData, today: CalendarDate, isCurrent: Bool) {
        guard let consistency = view.insights?.consistency else {
            // A week answer shown while the month loads says nothing about consistency.
            self = isCurrent ? .unavailable : .loading
            return
        }
        let first = view.weekStart.rawValue
        self = .figures(
            Figures(
                weeks: consistency.weeks.map { week in
                    week.days.map {
                        Day(date: $0.date, kind: CalendarDays.gridCellKind(date: $0.date, today: today, state: $0.state))
                    }
                },
                percent: consistency.percent.map { "\(JSNumber.string(JSNumber.round($0 * 100)))%" } ?? "—",
                streak: "\(consistency.streakWeeks)\(consistency.streakCapped ? "+" : "") wk",
                accessibilityLabel:
                    "Last 12 weeks, one square per day, \(CalendarText.longWeekdays[first]) to "
                    + "\(CalendarText.longWeekdays[(first + 6) % 7]): "
                    + "\(consistency.doneTotal) of \(consistency.dueTotal) planned sessions done"))
    }
}

/// The sheet of one day of the month.
public struct CalendarDaySummary: Sendable, Equatable {
    public struct Chip: Sendable, Equatable {
        public let text: String
        public let isScored: Bool
    }

    public struct Value: Sendable, Equatable, Identifiable {
        public let label: String
        /// A dash when Garmin gave none.
        public let value: String
        public var id: String { label }
    }

    public let title: String
    public let line: String
    public let chip: Chip?
    public let rows: [CalendarRow]
    public let hasUnsupported: Bool
    public let review: [GarminReviewViewData.Item]
    /// Garmin's values for the night before; nil with none at all.
    public let night: [Value]?

    /// Nil for a day the answer does not cover.
    public init?(
        date: CalendarDate, today: CalendarDate, view: CalendarViewData, review: [GarminReviewViewData.Item]
    ) {
        guard CalendarDays.isDayLoaded(view, date) else { return nil }
        let entries = CalendarDays.entriesByDate(view.entries)[date] ?? []
        title = CalendarText.dayTitle(date)
        line = CalendarDays.summarizeDay(date: date, today: today, entries: entries, done: view.done).line
        let effort = view.insights?.effort.days.first { $0.date == date }
        if effort?.kind.value == .scored, let level = effort?.level.flatMap(EffortLevel.init(rawValue:)) {
            chip = Chip(text: "\(level.label) · app estimate", isScored: true)
        } else if effort?.kind.value == .unscored {
            chip = Chip(text: "Done · not scored", isScored: false)
        } else {
            chip = nil
        }
        rows = CalendarRow.rows(entries, date: date, today: today, view: view, detailedMilestones: false)
        hasUnsupported = entries.contains { if case .unrecognized = $0 { true } else { false } }
        self.review = CalendarDays.reviewByDate(review)[date] ?? []
        if let night = view.nights[date], CalendarDays.nightHasData(night) {
            func number(_ value: Double) -> String { JSNumber.string(JSNumber.round(value)) }
            self.night = [
                Value(label: "Sleep", value: night.sleepS.map(HomeText.hoursMinutes) ?? "—"),
                Value(label: "Sleep score", value: night.sleepScore.map(number) ?? "—"),
                Value(label: "HRV", value: night.hrvMs.map { "\(number($0)) ms" } ?? "—"),
                Value(label: "Body Battery", value: night.bodyBattery.map(number) ?? "—"),
            ]
        } else {
            night = nil
        }
    }
}
