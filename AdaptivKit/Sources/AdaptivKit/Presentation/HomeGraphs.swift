import Foundation

/// The four graphs under Home's card: the last 7 days of sleep, HRV, resting heart rate and Body Battery, all
/// from Garmin. A day without data is a gap, never 0.
public struct HomeGraphs: Sendable, Equatable {
    public struct Day: Sendable, Equatable, Identifiable {
        public let date: CalendarDate
        /// "M", under the graphs.
        public let letter: String
        public let isToday: Bool

        public var id: CalendarDate { date }
    }

    public enum Stage: String, Sendable, CaseIterable {
        case deep = "Deep", light = "Light", rem = "REM", awake = "Awake"
    }

    public struct Night: Sendable, Equatable {
        /// From the bottom up; a stage Garmin did not give is left out.
        public let stages: [StagePart]
        /// Asleep, for a night without stages; the height of the bar is the stages' sum if there are any.
        public let asleepS: Double

        public var heightS: Double { stages.isEmpty ? asleepS : stages.reduce(0) { $0 + $1.seconds } }
    }

    public struct StagePart: Sendable, Equatable {
        public let stage: Stage
        public let seconds: Double
    }

    public struct Battery: Sendable, Equatable {
        /// At wake.
        public let top: Double
        /// The day's lowest value so far.
        public let bottom: Double
    }

    /// The dashed line.
    public static let sleepLineS: Double = 8 * 3600

    public let days: [Day]
    public let nights: [Night?]
    public let hrv: [Double?]
    /// Garmin's balanced range.
    public let hrvBand: ClosedRange<Double>?
    public let restingHeartRate: [Double?]
    public let battery: [Battery?]
    /// "7h 03m average"; nil without data.
    public let sleepText: String?
    public let hrvText: String?
    public let restingText: String?
    public let batteryText: String?

    public init(_ view: RecoveryViewData) {
        let dates = (0..<7).reversed().compactMap { try? CalendarMath.addDays(view.to, -$0) }
        days = dates.map {
            Day(date: $0, letter: String(DateText.weekdays[$0.weekday].prefix(1)), isToday: $0 == view.to)
        }
        let nights = Dictionary(view.sleeps.map { ($0.calendarDate, $0) }, uniquingKeysWith: { $1 })
        self.nights = dates.map { nights[$0].flatMap(Self.night) }
        let slept = dates.compactMap { nights[$0]?.totalSleepS }
        sleepText = Self.average(slept).map { "\(HomeText.hoursMinutes($0)) average" }

        var values: [String: [CalendarDate: Double]] = [:]
        for row in view.rows {
            if let value = row.value, value.isFinite { values[row.metricKey, default: [:]][row.calendarDate] = value }
        }
        func series(_ metric: WellnessMetric) -> [Double?] { dates.map { values[metric.rawValue]?[$0] } }
        func latest(_ metric: WellnessMetric) -> Double? { view.latest[metric.rawValue]?.value }

        hrv = series(.hrvOvernightAvg)
        hrvBand = RecoverySeries.band(
            low: latest(.hrvBaselineBalancedLow), high: latest(.hrvBaselineBalancedUpper))
        hrvText = hrvBand.map { "Typical \(Self.whole($0.lowerBound)) to \(Self.whole($0.upperBound)) ms" }
        restingHeartRate = series(.restingHeartRate)
        restingText = Self.average(restingHeartRate.compactMap { $0 }).map { "\(Self.whole($0)) bpm average" }
        battery = zip(series(.bodyBatteryAtWake), series(.bodyBatteryLow)).map { wake, low in
            guard let wake, let low, low <= wake else { return nil }
            return Battery(top: wake, bottom: low)
        }
        batteryText = (battery.last ?? nil).map { "\(Self.whole($0.top)) at wake, \(Self.whole($0.bottom)) lowest" }
    }

    private static func night(_ row: SleepRow) -> Night? {
        let stages = [
            (Stage.deep, row.deepS), (.light, row.lightS), (.rem, row.remS), (.awake, row.awakeS),
        ].compactMap { stage, seconds in
            seconds.flatMap { $0 > 0 ? StagePart(stage: stage, seconds: $0) : nil }
        }
        let staged = stages.filter { $0.stage != .awake }.reduce(0) { $0 + $1.seconds }
        guard let asleep = row.totalSleepS ?? (staged > 0 ? staged : nil) else { return nil }
        return Night(stages: stages, asleepS: asleep)
    }

    private static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    static func whole(_ value: Double) -> String { JSNumber.string(JSNumber.round(value)) }

    /// The scale of a line graph: the values and the band with some air, never flat.
    public static func scale(_ values: [Double?], band: ClosedRange<Double>? = nil) -> ClosedRange<Double>? {
        var known = values.compactMap { $0 }
        if known.isEmpty { return nil }
        if let band { known += [band.lowerBound, band.upperBound] }
        guard let low = known.min(), let high = known.max() else { return nil }
        let air = max((high - low) * 0.18, 1)
        return (low - air)...(high + air)
    }

    // MARK: - What a held finger reads

    /// "Mon 21 Dec · 7h 12m".
    public func sleepReading(_ index: Int) -> String {
        reading(index, nights[index].map { HomeText.hoursMinutes($0.asleepS) })
    }

    public func hrvReading(_ index: Int) -> String { reading(index, hrv[index].map { "\(Self.whole($0)) ms" }) }

    public func restingReading(_ index: Int) -> String {
        reading(index, restingHeartRate[index].map { "\(Self.whole($0)) bpm" })
    }

    public func batteryReading(_ index: Int) -> String {
        reading(index, battery[index].map { "\(Self.whole($0.top)) at wake, \(Self.whole($0.bottom)) lowest" })
    }

    /// "1:24" of a night's stage; nil when Garmin gave none.
    public func stageTime(_ stage: Stage, night index: Int) -> String? {
        nights[index]?.stages.first { $0.stage == stage }.map { RecoveryText.stageHoursMinutes($0.seconds) }
    }

    private func reading(_ index: Int, _ value: String?) -> String {
        "\(HomeText.dayMonth(days[index].date, withWeekday: true)) · \(value ?? "No data")"
    }

    /// What VoiceOver reads for a series.
    public func spoken(_ name: String, _ values: [Double?], unit: String) -> String {
        let list = values.map { $0.map(Self.whole) ?? "no data" }.joined(separator: ", ")
        return "\(name) for the last 7 days: \(list) \(unit)"
    }

    public var spokenSleep: String {
        "Sleep for the last 7 nights: "
            + nights.map { $0.map { HomeText.hoursMinutes($0.asleepS) } ?? "no data" }.joined(separator: ", ")
    }

    public var spokenBattery: String {
        "Body Battery at wake and lowest for the last 7 days: "
            + battery.map { $0.map { "\(Self.whole($0.top)) to \(Self.whole($0.bottom))" } ?? "no data" }
            .joined(separator: ", ")
    }
}

/// The primary goal's page: days to go, a bar for every week and what is on the way.
public struct GoalBuildPage: Sendable, Equatable {
    public struct Week: Sendable, Equatable, Identifiable {
        public let id: CalendarDate
        /// 0...1 of the tallest bar; nil for a week not planned yet.
        public let planned: Double?
        public let done: Double
        public let isCurrent: Bool
        /// "Week of 21 Dec".
        public let name: String
        /// "2h 10m of 7h 35m", or "Not planned yet".
        public let time: String
    }

    public struct Group: Sendable, Equatable, Identifiable {
        public let id: String
        public let label: String
        public let weeks: [Week]
        public let isCurrent: Bool
    }

    public struct Stop: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let date: String
        public let name: String
        /// "in 6 weeks".
        public let remaining: String
    }

    public let days: String?
    public let daysUnit: String
    public let name: String
    public let date: String?
    /// "2h 10m of 7h 35m".
    public let thisWeek: String?
    public let groups: [Group]
    public let hasUnplanned: Bool
    public let stops: [Stop]
    /// "Planned to 10 Jan", for a plan of one's own that has open weeks.
    public let plannedTo: String?

    public init(_ view: GoalViewData) {
        name = view.goal.name
        let remaining = view.progress.daysToTarget
        days = remaining.map { "\(abs($0))" }
        daysUnit = remaining.map { $0 < 0 ? (abs($0) == 1 ? "day ago" : "days ago") : $0 == 1 ? "day to go" : "days to go" } ?? ""
        date = view.goal.targetDate.map {
            HomeText.dayMonth($0, withWeekday: true, currentYear: view.today.year)
        }
        thisWeek = view.thisWeek.map {
            "\(HomeText.hoursMinutes($0.doneS)) of \(HomeText.hoursMinutes($0.plannedS))"
        }
        let build = view.build
        let all = build?.groups.flatMap(\.weeks) ?? []
        let tallest = max(all.map { max($0.plannedS ?? 0, $0.doneS) }.max() ?? 0, 1)
        groups = (build?.groups ?? []).map { group in
            Group(
                id: group.key, label: group.label,
                weeks: group.weeks.map { week in
                    Week(
                        id: week.weekStart, planned: week.plannedS.map { $0 / tallest }, done: week.doneS / tallest,
                        isCurrent: week.state.value == .current, name: "Week of \(HomeText.dayMonth(week.weekStart))",
                        time: Self.time(week.plannedS, week.doneS, isPast: week.state.value == .past))
                },
                isCurrent: group.weeks.contains { $0.state.value == .current })
        }
        hasUnplanned = all.contains { $0.plannedS == nil && $0.state.value != .past }
        let lastPlanned = all.last { $0.plannedS != nil }.flatMap { try? CalendarMath.addDays($0.weekStart, 6) }
        plannedTo =
            build?.kind.value == .month && hasUnplanned
            ? lastPlanned.map { "Planned to \(HomeText.dayMonth($0))" } : nil
        stops = view.goal.milestones.filter { $0.date >= view.today }.sorted { $0.date < $1.date }.map {
            Stop(
                id: $0.id, date: HomeText.dayMonth($0.date), name: $0.name,
                remaining: Self.remaining(HomeText.daysUntil(view.today, $0.date)))
        }
    }

    private static func time(_ planned: Double?, _ done: Double, isPast: Bool) -> String {
        if let planned, planned > 0 { return "\(HomeText.hoursMinutes(done)) of \(HomeText.hoursMinutes(planned))" }
        if done > 0 { return "\(HomeText.hoursMinutes(done)) done" }
        return planned == nil && !isPast ? "Not planned yet" : "Nothing planned"
    }

    static func remaining(_ days: Int) -> String {
        switch days {
        case 0: "today"
        case 1: "tomorrow"
        case ..<14: "in \(days) days"
        default: "in \(Int(JSNumber.round(Double(days) / 7))) weeks"
        }
    }
}
