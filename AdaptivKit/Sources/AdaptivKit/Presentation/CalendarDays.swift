import Foundation

// Ports of the Calendar's pure logic: `domain/calendar/{day-sheet,week,view}.ts` and the helpers of
// `calendar/month-view.tsx` and `calendar-shared.ts`. Missing values stay nil, never zero.

/// A planned workout or a session without a plan.
public enum CalendarWorkout: Sendable, Equatable {
    case planned(CalendarEntry.PlannedEntry)
    case session(CalendarEntry.SessionEntry)

    public var id: UUID {
        switch self {
        case .planned(let entry): entry.id
        case .session(let entry): entry.id
        }
    }

    public var date: CalendarDate {
        switch self {
        case .planned(let entry): entry.date
        case .session(let entry): entry.date
        }
    }

    public var status: String {
        switch self {
        case .planned(let entry): entry.status.rawValue
        case .session(let entry): entry.status.rawValue
        }
    }

    public var kind: String {
        switch self {
        case .planned(let entry): entry.kind.rawValue
        case .session(let entry): entry.kind.rawValue
        }
    }

    /// Only a plan names its sport.
    public var sport: String? {
        if case .planned(let entry) = self { entry.sport?.rawValue } else { nil }
    }

    /// "strength", the cardio sport, or "other".
    public var type: String {
        kind == "strength" ? "strength" : sport ?? "other"
    }

    /// Another workout took its place: it is neither planned nor missed.
    public var isReplaced: Bool {
        if case .planned(let entry) = self { entry.replaced } else { false }
    }
}

extension CalendarEntry {
    public var workout: CalendarWorkout? {
        switch self {
        case .planned(let entry): .planned(entry)
        case .session(let entry): .session(entry)
        case .goalTarget, .milestone, .unrecognized: nil
        }
    }
}

/// Where a tap on an entry leads.
public enum CalendarTarget: Sendable, Hashable {
    case workout(UUID)
    case session(UUID)
    case goal(UUID)
}

/// App-estimated effort of a day, 1 to 4.
public enum EffortLevel: Int, Sendable, CaseIterable {
    case light = 1
    case moderate, hard, veryHard

    public var label: String {
        switch self {
        case .light: "Light"
        case .moderate: "Moderate"
        case .hard: "Hard"
        case .veryHard: "Very hard"
        }
    }

    /// The share of the accent colour in the cell.
    public var shade: Double {
        switch self {
        case .light: 0.22
        case .moderate: 0.45
        case .hard: 0.7
        case .veryHard: 1
        }
    }
}

/// What one month-grid cell shows.
public struct MonthCell: Sendable, Equatable {
    public enum Fill: Sendable, Equatable {
        /// The day's effort.
        case level(EffortLevel)
        /// Something done, with no effort score.
        case done
        case empty
    }

    public let fill: Fill
    /// A planned workout is still ahead (dashed outline).
    public let planned: Bool
    /// A past planned workout was not done (the cross).
    public let missed: Bool
    public let isToday: Bool
    /// Workout types for the dots: at most 3, in entry order, replaced plans left out.
    public let dots: [String]
    public let hasGoal: Bool

    public var level: EffortLevel? {
        if case .level(let level) = fill { level } else { nil }
    }
}

public struct DaySummary: Sendable, Equatable {
    public let total: Int
    public let done: Int
    public let ahead: Int
    /// Nil unless every done workout has a duration: a partial sum would misstate the day.
    public let totalDurationS: Double?
    /// "2 of 2 done · 1 h 09 total", "2 planned", "Nothing planned", "Rest day".
    public let line: String
}

public struct WeekTotals: Sendable, Equatable {
    /// Nil unless there is a done workout and every one has a duration.
    public let doneS: Double?
    /// Known planned durations of plans that are neither skipped nor replaced.
    public let plannedS: Double?
}

/// How a day of the 12-week grid is drawn.
public enum ConsistencyCellKind: Sendable, Equatable {
    case done, missed, partial, planned, rest, future
}

/// The word at the end of a workout row.
public enum CalendarRowStatus: Sendable, Equatable {
    case done, skipped, missed, live, paused
    case other(String)

    public var text: String {
        switch self {
        case .done: "Done"
        case .skipped: "Skipped"
        case .missed: "Missed"
        case .live: "LIVE"
        case .paused: "PAUSED"
        case .other(let text): text
        }
    }
}

public enum CalendarDays {
    private static let finished: Set<String> = ["completed", "incomplete"]
    private static let missable: Set<String> = ["planned", "skipped"]

    /// Entries by date; days without entries are absent.
    public static func entriesByDate(_ entries: [CalendarEntry]) -> [CalendarDate: [CalendarEntry]] {
        var result: [CalendarDate: [CalendarEntry]] = [:]
        for entry in entries {
            if let date = entry.date { result[date, default: []].append(entry) }
        }
        return result
    }

    /// Whether the answer covers `day`. A day outside it is unknown, not empty.
    public static func isDayLoaded(_ day: CalendarDate, from: CalendarDate, to: CalendarDate) -> Bool {
        day >= from && day <= to
    }

    public static func isDayLoaded(_ view: CalendarViewData?, _ day: CalendarDate) -> Bool {
        guard let view else { return false }
        return isDayLoaded(day, from: view.from, to: view.to)
    }

    /// By the entry's own id, else (a plan) through its session.
    public static func doneInfo(_ workout: CalendarWorkout, _ done: [UUID: CalendarDone]) -> CalendarDone? {
        if let info = done[workout.id] { return info }
        guard case .planned(let entry) = workout, let session = entry.sessionId else { return nil }
        return done[session]
    }

    /// A finished session or a confirmed linked Garmin activity.
    public static func isDone(_ workout: CalendarWorkout, _ done: [UUID: CalendarDone]) -> Bool {
        finished.contains(workout.status) || doneInfo(workout, done) != nil
    }

    /// A past planned workout that was not done, also an explicit skip.
    public static func isMissed(
        _ workout: CalendarWorkout, date: CalendarDate, today: CalendarDate, _ done: [UUID: CalendarDone]
    ) -> Bool {
        guard case .planned(let entry) = workout, !entry.replaced, !entry.adhoc else { return false }
        return date < today && missable.contains(workout.status) && !isDone(workout, done)
    }

    /// Today or later, not started, not done.
    public static func isAhead(
        _ workout: CalendarWorkout, date: CalendarDate, today: CalendarDate, _ done: [UUID: CalendarDone]
    ) -> Bool {
        guard case .planned(let entry) = workout, !entry.replaced, !entry.adhoc else { return false }
        return date >= today && workout.status == "planned" && !isDone(workout, done)
    }

    /// - Parameter effort: Nil when effort was not loaded: the cell is then never shaded.
    public static func monthCell(
        date: CalendarDate, today: CalendarDate, entries: [CalendarEntry],
        effort: CalendarInsights.Effort.Day?, done: [UUID: CalendarDone]
    ) -> MonthCell {
        let workouts = entries.compactMap(\.workout)
        let anyDone = (effort?.doneCount ?? 0) > 0 || workouts.contains { isDone($0, done) }
        let level = effort?.kind.value == .scored ? effort?.level.flatMap(EffortLevel.init(rawValue:)) : nil
        let fill: MonthCell.Fill = level.map { .level($0) } ?? (anyDone ? .done : .empty)
        return MonthCell(
            fill: fill,
            planned: !anyDone && workouts.contains { isAhead($0, date: date, today: today, done) },
            missed: workouts.contains { isMissed($0, date: date, today: today, done) },
            isToday: date == today,
            dots: Array(workouts.filter { !$0.isReplaced }.prefix(3).map(\.type)),
            hasGoal: entries.contains { entry in
                switch entry {
                case .goalTarget, .milestone: true
                case .planned, .session, .unrecognized: false
                }
            })
    }

    public static func summarizeDay(
        date: CalendarDate, today: CalendarDate, entries: [CalendarEntry], done: [UUID: CalendarDone]
    ) -> DaySummary {
        let workouts = entries.compactMap(\.workout).filter { !$0.isReplaced }
        let finishedOnes = workouts.filter { isDone($0, done) }
        let durations = finishedOnes.compactMap { doneInfo($0, done)?.durationS }
        let total = workouts.count
        let duration =
            !finishedOnes.isEmpty && durations.count == finishedOnes.count ? durations.reduce(0, +) : nil
        let ahead = workouts.filter { isAhead($0, date: date, today: today, done) }.count
        let line: String
        if total == 0 {
            line = date >= today ? "Nothing planned" : "Rest day"
        } else if finishedOnes.isEmpty && ahead == total {
            line = "\(total) planned"
        } else {
            var text = "\(finishedOnes.count) of \(total) done"
            if let duration, duration > 0 { text += " · \(CalendarText.totalTime(duration)) total" }
            line = text
        }
        return DaySummary(total: total, done: finishedOnes.count, ahead: ahead, totalDurationS: duration, line: line)
    }

    public static func weekTotals(_ entries: [CalendarEntry], done: [UUID: CalendarDone]) -> WeekTotals {
        let workouts = entries.compactMap(\.workout)
        let finishedOnes = workouts.filter { !$0.isReplaced && isDone($0, done) }
        let durations = finishedOnes.compactMap { doneInfo($0, done)?.durationS }
        let doneS =
            !finishedOnes.isEmpty && durations.count == finishedOnes.count ? durations.reduce(0, +) : nil
        var planned = 0
        for case .planned(let entry) in workouts where !entry.replaced && entry.status.rawValue != "skipped" {
            planned += entry.durationS ?? 0
        }
        return WeekTotals(
            doneS: doneS.flatMap { $0 > 0 ? $0 : nil },
            plannedS: planned > 0 ? Double(planned) : nil)
    }

    /// True when a night has at least one Garmin value.
    public static func nightHasData(_ night: CalendarNight?) -> Bool {
        guard let night else { return false }
        return night.sleepS != nil || night.sleepScore != nil || night.hrvMs != nil || night.bodyBattery != nil
    }

    /// A future day with nothing planned is `future`. A state this build does not know claims nothing.
    public static func gridCellKind(
        date: CalendarDate, today: CalendarDate, state: ServerValue<CalendarInsights.Consistency.Day.State>
    ) -> ConsistencyCellKind {
        switch state.value {
        case .done: .done
        case .missed: .missed
        case .partial: .partial
        case .planned: .planned
        case .rest: date > today ? .future : .rest
        case nil: .future
        }
    }

    /// The second line of a done workout. Missing parts are left out.
    public static func doneRowMeta(_ info: CalendarDone?, sport: String?, unit: DistanceUnit) -> String {
        guard let info else { return "Logged in app" }
        var parts: [String] = []
        if let distance = info.distanceM {
            parts.append(HomeText.planDistance(distance, sport: sport, unit))
        }
        if let duration = info.durationS {
            parts.append(
                info.garmin
                    ? DurationText.format(seconds: JSNumber.round(duration))
                    : "\(JSNumber.string(JSNumber.round(duration / 60))) min")
        }
        if let heartRate = info.avgHrBpm { parts.append("avg HR \(JSNumber.string(JSNumber.round(heartRate)))") }
        parts.append(info.garmin ? "Garmin" : "logged in app")
        return parts.joined(separator: " · ")
    }

    /// The second line of a workout row.
    public static func rowMeta(
        _ workout: CalendarWorkout, info: CalendarDone?, isDone: Bool, unit: DistanceUnit
    ) -> String {
        if isDone {
            let sport: String? =
                if case .planned = workout { workout.sport } else { ActivityText.cardioSport(info?.sport) }
            return doneRowMeta(info, sport: sport, unit: unit)
        }
        guard case .planned(let entry) = workout else { return HomeText.statusLabel(workout.status) }
        let parts = [TimeFormat.formatTime12(entry.time), entry.durationS.flatMap(minutes)].compactMap { $0 }
        if !parts.isEmpty { return parts.joined(separator: " · ") }
        return workout.kind == "strength" ? "Strength" : workout.sport.map(HomeText.sportLabel) ?? "Cardio"
    }

    private static func minutes(_ seconds: Int) -> String? {
        seconds == 0 ? nil : "\(JSNumber.string(JSNumber.round(Double(seconds) / 60))) min"
    }

    public static func rowStatus(
        _ workout: CalendarWorkout, date: CalendarDate, today: CalendarDate, done: [UUID: CalendarDone]
    ) -> CalendarRowStatus {
        if isDone(workout, done) { return .done }
        if isMissed(workout, date: date, today: today, done) {
            return workout.status == "skipped" ? .skipped : .missed
        }
        if workout.status == "paused" { return .paused }
        if workout.status == "in_progress" { return .live }
        return .other(HomeText.statusLabel(workout.status, replaced: workout.isReplaced))
    }

    /// A planned workout that was started opens its session, not the plan. Nil for an entry this
    /// build does not know.
    public static func target(_ entry: CalendarEntry) -> CalendarTarget? {
        switch entry {
        case .planned(let planned): planned.sessionId.map(CalendarTarget.session) ?? .workout(planned.id)
        case .session(let session): .session(session.id)
        case .goalTarget(let goal): .goal(goal.goalId)
        case .milestone(let milestone): .goal(milestone.goalId)
        case .unrecognized: nil
        }
    }

    public static func title(_ entry: CalendarEntry) -> String {
        switch entry {
        case .planned(let planned): planned.title
        case .session(let session): "Unplanned \(session.kind.rawValue) session"
        case .goalTarget(let goal): goal.name
        case .milestone(let milestone): milestone.name
        case .unrecognized: ""
        }
    }

    /// The whole spoken label of a month cell.
    public static func cellLabel(
        date: CalendarDate, today: CalendarDate, cell: MonthCell, effort: CalendarInsights.Effort.Day?, review: Int
    ) -> String {
        var parts = [CalendarText.longDate(date)]
        if date == today { parts.append("today") }
        if let level = cell.level {
            parts.append("\(level.label) effort (app estimate)")
        } else if cell.fill == .done {
            parts.append("done, effort not scored")
        }
        if cell.planned { parts.append("planned") }
        if cell.missed { parts.append("missed") }
        if review > 0 { parts.append("\(review) Garmin \(review == 1 ? "activity" : "activities") to review") }
        if cell.fill == .empty && !cell.planned && !cell.missed && effort == nil && review == 0 {
            parts.append("nothing logged")
        }
        return parts.joined(separator: ", ")
    }

    /// Activities waiting for review by their local date, in the order received.
    public static func reviewByDate(
        _ items: [GarminReviewViewData.Item]
    ) -> [CalendarDate: [GarminReviewViewData.Item]] {
        Dictionary(grouping: items, by: \.localDate)
    }
}
