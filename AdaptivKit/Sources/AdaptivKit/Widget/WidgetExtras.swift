import Foundation

/// What the other widgets show: the goal, how steady the training is, and the morning. Raw dates and
/// amounts, so that the widget works out "days to go" on the day it is looked at.
public struct WidgetExtras: Sendable, Equatable, Codable {
    public struct Goal: Sendable, Equatable, Codable {
        public struct Week: Sendable, Equatable, Codable {
            public let start: CalendarDate
            /// Parts of the highest week, 0 to 1. Nil: not planned yet.
            public let planned: Double?
            public let done: Double
        }

        public let id: UUID
        public let name: String
        public let targetDate: CalendarDate?
        /// The server's path of its picture.
        public let picture: String?
        /// "2h 10m of 7h 35m", of the week it was saved in.
        public let thisWeek: String?
        public let weeks: [Week]
        /// The phase it was saved in: "Base".
        public let phase: String?
    }

    public struct Day: Sendable, Equatable, Codable {
        public let date: CalendarDate
        public let doneS: Double
    }

    public struct Training: Sendable, Equatable, Codable {
        public let from: CalendarDate
        public let days: [Day]
        public let daysPerWeek: Double?
        public let weeksInARow: Int
        public let goalDays: Int
    }

    public struct Workout: Sendable, Equatable, Codable {
        /// "strength", the cardio sport, or "other".
        public let type: String
        public let title: String
        /// "5:30 PM".
        public let time: String?
        /// "60 min, 4 × 8 min at 235 W".
        public let detail: String?
    }

    public struct Morning: Sendable, Equatable, Codable {
        public let date: CalendarDate
        /// The day's workouts still to do, in order.
        public let workouts: [Workout]
        /// Of the night before `date`; nil when Garmin has none.
        public let sleepScore: Double?
        public let hrvMs: Double?
    }

    public let goal: Goal?
    public let training: Training?
    public let morning: Morning?

    public init(goal: Goal?, training: Training?, morning: Morning?) {
        self.goal = goal
        self.training = training
        self.morning = morning
    }

    /// - Parameters: what was read; what could not be read keeps `old`.
    public init(home: HomeViewData?, goal: GoalViewData?, training: CalendarTraining?, old: WidgetExtras?) {
        self.goal = home == nil ? old?.goal : home?.goal == nil ? nil : goal.map(Goal.init) ?? old?.goal
        self.training = training.map { value in
            Training(
                from: value.from, days: value.days.map { Day(date: $0.date, doneS: $0.doneS) },
                daysPerWeek: value.daysPerWeek, weeksInARow: value.weeksInARow, goalDays: value.goalDays)
        } ?? old?.training
        morning = home.map(Morning.init) ?? old?.morning
    }
}

extension WidgetExtras.Goal {
    init(_ view: GoalViewData) {
        let page = GoalBuildPage(view)
        self.init(
            id: view.goal.id, name: view.goal.name, targetDate: view.goal.targetDate, picture: view.goal.image.src,
            thisWeek: page.thisWeek,
            weeks: page.groups.flatMap(\.weeks).map { .init(start: $0.id, planned: $0.planned, done: $0.done) },
            phase: page.groups.first(where: \.isCurrent)?.label)
    }
}

extension WidgetExtras.Morning {
    init(_ home: HomeViewData) {
        var night: RecoveryReading?
        if case .ok(let reading)? = home.recovery, reading.wakeDate == home.today { night = reading }
        self.init(
            date: home.today,
            workouts: home.todays.filter { $0.status.value == .planned }.map { workout in
                WidgetExtras.Workout(
                    type: workout.kind.value == .strength ? "strength" : workout.sport?.rawValue ?? "other",
                    title: workout.title, time: TimeFormat.formatTime12(workout.scheduledTime),
                    detail: [HomeText.plannedMinutes(workout.plannedDurationS), workout.detail].compactMap { $0 }
                        .joined(separator: ", "))
            },
            sleepScore: night?.sleepScore?.value, hrvMs: night?.hrvMs)
    }
}

/// "172 days to go", at one moment.
public struct DaysToGo: Sendable, Equatable {
    public let number: String
    /// "days to go", "day to go" or "today".
    public let words: String
    public let name: String

    /// Nil without a goal with a date still to come.
    public init?(_ goal: WidgetExtras.Goal?, today: CalendarDate) {
        guard let goal, let target = goal.targetDate else { return nil }
        let days = target.epochDays - today.epochDays
        guard days >= 0 else { return nil }
        number = "\(days)"
        words = days == 0 ? "it is today" : days == 1 ? "day to go" : "days to go"
        name = goal.name
    }
}

/// The consistency widgets at one moment.
public struct Consistency: Sendable, Equatable {
    /// Weeks from left to right, days from top to bottom: 0 (rest) to 4; nil for a day still to come.
    public let columns: [[Int?]]
    public let daysPerWeek: String
    public let weeksInARow: String
    /// Days trained this week, and how many a week needs to count.
    public let thisWeek: Int
    public let goalDays: Int

    public init?(_ training: WidgetExtras.Training?, today: CalendarDate) {
        guard let training, let start = Self.weekStart(training.from, today),
            let map = CalendarHeatMap(
                CalendarTraining(
                    from: training.from, to: max(today, training.from),
                    days: training.days.map { .init(date: $0.date, doneS: $0.doneS) },
                    daysPerWeek: training.daysPerWeek, weeksInARow: training.weeksInARow, goalDays: training.goalDays),
                today: today)
        else { return nil }
        columns = map.columns.map(\.levels)
        daysPerWeek = map.daysPerWeek
        weeksInARow = map.weeksInARow
        thisWeek = training.days.filter { $0.date >= start && $0.date <= today && $0.doneS > 0 }.count
        goalDays = training.goalDays
    }

    /// The training starts on the profile's first day of the week.
    private static func weekStart(_ from: CalendarDate, _ today: CalendarDate) -> CalendarDate? {
        let days = today.epochDays - from.epochDays
        guard days >= 0 else { return nil }
        return try? CalendarMath.addDays(from, days / 7 * 7)
    }
}
