import Foundation

// What the Recovery screen shows, derived from the view. Port of the web app's recovery page.

/// Last night. A missing value is said to be missing, never shown as zero.
public struct RecoverySleepBlock: Sendable, Equatable {
    public struct Stage: Sendable, Equatable {
        public enum Kind: String, Sendable {
            case deep, light, rem, awake
        }

        public let kind: Kind
        public let label: String
        public let seconds: Double
    }

    public let scoreText: String
    public let scoreSpoken: String
    public let duration: String
    /// Calculated against the previous calendar day.
    public let change: RecoveryText.Change?
    /// The stages that have time, in bar order.
    public let stages: [Stage]
    public let stagesSummary: String
    public let bed: String?
    public let wake: String?
    public let naps: String?

    public static let noStages = "No sleep stages from Garmin for this night."
    public static let noTimeline = "Stage timeline not provided by Garmin; the bar shows each stage's total."
    public static let noTimes = "Bed and wake times unavailable (no UTC offset or timestamps from Garmin)."

    public var stagesLabel: String {
        let parts = stages.map { "\($0.label) \(RecoveryText.stageHoursMinutes($0.seconds))" }
        return "Garmin sleep stages: \(parts.joined(separator: ", "))"
    }

    init(_ sleep: SleepRow, view: RecoveryViewData) {
        // Only values of this night.
        func own(_ metric: WellnessMetric) -> WellnessRow? {
            view.latest(metric).flatMap { $0.calendarDate == sleep.calendarDate ? $0 : nil }
        }
        let score = sleep.sourceSleepScore ?? own(.sleepScore)?.value
        let qualifier = RecoveryText.prettyEnum(own(.sleepScoreQualifier)?.valueText)
        if let score {
            let tail = qualifier.map { " · \($0)" } ?? ""
            scoreText = "Sleep score \(RecoveryText.rounded(score))\(tail)"
            scoreSpoken = "Garmin \(scoreText.lowercased())"
        } else {
            scoreText = "Sleep score: no data"
            scoreSpoken = "Garmin sleep score: no data"
        }
        duration = RecoveryText.hoursMinutes(sleep.totalSleepS)
        let previous = RecoveryText.previousDay(sleep.calendarDate).flatMap { date in
            view.sleeps.first { $0.calendarDate == date }?.totalSleepS
        }
        change = RecoveryText.dayOverDay(sleep.totalSleepS, previous).map(RecoveryText.change)

        let all: [(Stage.Kind, String, Double?)] = [
            (.deep, "Deep", sleep.deepS), (.light, "Light", sleep.lightS), (.rem, "REM", sleep.remS),
            (.awake, "Awake", sleep.awakeS),
        ]
        let present = all.compactMap { kind, label, seconds -> Stage? in
            guard let seconds, seconds.isFinite, seconds > 0 else { return nil }
            return Stage(kind: kind, label: label, seconds: seconds)
        }
        stages = present
        stagesSummary = present.filter { $0.kind != .awake }
            .map { "\($0.label) \(RecoveryText.stageHoursMinutes($0.seconds))" }
            .joined(separator: " · ")

        func clock(_ instant: Instant?, _ offset: Int?) -> String? {
            guard let instant, let offset else { return nil }
            return RecoveryText.localClock(instant, offsetMinutes: offset)
        }
        bed = clock(sleep.sleepStart, sleep.extraMetrics.utcOffsetStartMin)
        wake = clock(sleep.sleepEnd, sleep.extraMetrics.utcOffsetEndMin)
        naps = sleep.napS.map { "Naps: \($0 == 0 ? "none" : RecoveryText.hoursMinutes($0))" }
    }
}

/// Overnight HRV: the newest value and a bar per day on Garmin's baseline band.
public struct RecoveryHRVBlock: Sendable, Equatable {
    public struct Bar: Sendable, Equatable {
        public let position: Int
        public let value: Double
        /// The newest day with data.
        public let isLatest: Bool
    }

    /// "Baseline 55–71".
    public let baselineText: String?
    /// "66", or a dash.
    public let value: String
    /// "ms · Balanced"; nil without a value.
    public let unit: String?
    /// Set when the value is not of the night above.
    public let staleText: String?
    public let points: [RecoveryDayPoint]
    public let band: ClosedRange<Double>?
    public let summary: String

    public static let emptyText = "No overnight HRV from Garmin in this range."

    public var bars: [Bar] {
        let last = points.lastIndex { $0.value != nil }
        return points.enumerated().compactMap { position, point in
            point.value.map { Bar(position: position, value: $0, isLatest: position == last) }
        }
    }

    /// Bars start at 0 ms, so that heights compare honestly.
    public var domain: ClosedRange<Double> {
        let high = max(points.compactMap(\.value).max() ?? 0, band?.upperBound ?? 0)
        return 0...(high > 0 ? high * 1.12 : 1)
    }

    /// The weekday initial of each day in a week; nil for a longer range.
    public var initials: [String]? {
        points.count <= 7 ? points.map { String(RecoveryText.day($0.date).prefix(1)) } : nil
    }

    public func position(nearest x: Double) -> Int? {
        RecoverySeries.position(nearest: x, count: points.count)
    }

    public func tip(at position: Int) -> String? {
        guard points.indices.contains(position) else { return nil }
        let point = points[position]
        return "\(RecoveryText.day(point.date)) · \(point.value.map { "\(RecoveryText.fixed($0, decimals: 0)) ms" } ?? "No data")"
    }

    init(_ view: RecoveryViewData, night: CalendarDate?) {
        let average = view.latest(.hrvOvernightAvg)
        let status = RecoveryText.prettyEnum(view.latest(.hrvStatus)?.valueText)
        let low = view.latest(.hrvBaselineBalancedLow)?.value
        let high = view.latest(.hrvBaselineBalancedUpper)?.value
        let baseline = low.flatMap { low in
            high.map { "\(RecoveryText.rounded(low))–\(RecoveryText.rounded($0))" }
        }
        baselineText = baseline.map { "Baseline \($0)" }
        value = average?.value.map(RecoveryText.rounded) ?? "—"
        unit = average?.value == nil ? nil : "ms\(status.map { " · \($0)" } ?? "")"
        staleText = average.flatMap { row in
            night != nil && row.calendarDate != night
                ? "Latest from Garmin: \(RecoveryText.day(row.calendarDate))" : nil
        }
        let series = RecoverySeries.daily(
            view.rows.filter { $0.metricKey == WellnessMetric.hrvOvernightAvg.rawValue }
                .map { (date: $0.calendarDate, value: $0.value) },
            from: view.from, to: view.to)
        points = series
        band = RecoverySeries.band(low: low, high: high)
        var text =
            "Overnight HRV per day, \(RecoveryText.day(view.from)) to \(RecoveryText.day(view.to)), "
            + "\(RecoverySeries.coverage(series).daysWithData) of \(series.count) days with data"
        if let low, let high {
            text += "; shaded band is Garmin's baseline \(RecoveryText.rounded(low)) to \(RecoveryText.rounded(high))"
        }
        summary = text
    }
}

/// Resting heart rate, Body Battery at wake and stress.
public struct RecoveryTile: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable {
        case restingHeartRate, bodyBattery, stress
    }

    public let kind: Kind
    public let label: String
    public let value: String?
    /// "no data" without a value.
    public let detail: String

    public var id: Kind { kind }

    public var accessibilityLabel: String {
        value.map { "\(label): \($0) (Garmin), \(detail)" } ?? "\(label): no data"
    }

    init(kind: Kind, label: String, value: Double?, detail: String) {
        self.kind = kind
        self.label = label
        self.value = value.map(RecoveryText.rounded)
        self.detail = value == nil ? "no data" : detail
    }

    static func all(_ view: RecoveryViewData, night: CalendarDate?) -> [RecoveryTile] {
        func when(_ row: WellnessRow?) -> String {
            guard let row, let night, row.calendarDate != night else { return "" }
            return " · \(HomeText.dayMonth(row.calendarDate))"
        }

        let resting = view.latest(.restingHeartRate)
        var restingDetail = "bpm"
        if let resting {
            // The seven days ending on the newest value, of which at least three need data.
            let end = resting.calendarDate
            let start = (try? CalendarMath.addDays(end, -6)) ?? end
            let week = RecoverySeries.daily(
                view.rows.filter { $0.metricKey == WellnessMetric.restingHeartRate.rawValue }
                    .map { (date: $0.calendarDate, value: $0.value) },
                from: start, to: end)
            let coverage = RecoverySeries.coverage(week)
            if let average = coverage.average, coverage.daysWithData >= 3 {
                restingDetail += " · 7-day avg \(RecoveryText.rounded(average))"
            }
        }

        let battery = view.latest(.bodyBatteryAtWake)
        var batteryDetail = "at wake"
        if let high = view.latest(.bodyBatteryHigh), high.calendarDate == battery?.calendarDate,
            let value = high.value
        {
            batteryDetail += " · high \(RecoveryText.rounded(value))"
        }

        let stress = view.latest(.stressAvg)
        return [
            RecoveryTile(
                kind: .restingHeartRate, label: "Resting HR", value: resting?.value,
                detail: restingDetail + when(resting)),
            RecoveryTile(
                kind: .bodyBattery, label: "Body Batt.", value: battery?.value, detail: batteryDetail + when(battery)),
            RecoveryTile(kind: .stress, label: "Stress", value: stress?.value, detail: "daily avg" + when(stress)),
        ]
    }
}

/// One line of "Recovery today": the newest value of a metric, with its own date.
public struct RecoveryTodayRow: Sendable, Equatable, Identifiable {
    public let label: String
    public let value: String?
    /// Only with a value.
    public let date: String?
    public let change: RecoveryText.Change?

    public var id: String { label }

    public var accessibilityLabel: String {
        "\(label): \([value ?? "no data", change?.spoken, date].compactMap { $0 }.joined(separator: ", "))"
    }

    init(label: String, value: String?, date: CalendarDate?, change: RecoveryText.Change? = nil) {
        self.label = label
        self.value = value
        self.date = value == nil ? nil : date.map { RecoveryText.day($0) }
        self.change = value == nil ? nil : change
    }

    static func all(_ view: RecoveryViewData) -> [RecoveryTodayRow] {
        func item(
            _ label: String, _ metric: WellnessMetric, unit: String = "", decimals: Int = 0, compare: Bool = false
        ) -> RecoveryTodayRow {
            guard let row = view.latest(metric) else { return RecoveryTodayRow(label: label, value: nil, date: nil) }
            let number = row.value.map {
                "\(RecoveryText.fixed($0, decimals: decimals))\(unit.isEmpty ? "" : " \(unit)")"
            }
            let text = row.valueText ?? number
            var change: RecoveryText.Change?
            if compare, let date = RecoveryText.previousDay(row.calendarDate) {
                // The trend rows cover the range; outside it no change is shown.
                let previous = view.rows.first { $0.metricKey == metric.rawValue && $0.calendarDate == date }?.value
                change = RecoveryText.dayOverDay(row.value, previous).map(RecoveryText.change)
            }
            return RecoveryTodayRow(
                label: label, value: text?.isEmpty == true ? nil : text, date: row.calendarDate, change: change)
        }

        let low = view.latest(.hrvBaselineBalancedLow)
        let baseline = low?.value.flatMap { low in
            view.latest(.hrvBaselineBalancedUpper)?.value.map {
                "\(RecoveryText.rounded(low))–\(RecoveryText.rounded($0)) ms"
            }
        }
        return [
            item("Garmin HRV overnight avg", .hrvOvernightAvg, unit: "ms", compare: true),
            item("Garmin HRV status", .hrvStatus),
            RecoveryTodayRow(label: "Garmin HRV baseline", value: baseline, date: low?.calendarDate),
            item("Resting heart rate", .restingHeartRate, unit: "bpm"),
            item("Garmin Body Battery at wake", .bodyBatteryAtWake),
            item("Garmin Body Battery high", .bodyBatteryHigh),
            item("Garmin Body Battery low", .bodyBatteryLow),
            item("Average stress (Garmin)", .stressAvg),
            item("Respiration", .respirationAvg, unit: "brpm", decimals: 1),
        ]
    }
}

/// The whole page for one answer. All of its dates are Garmin's calendar dates.
public struct RecoveryPage: Sendable, Equatable {
    public static let title = "Recovery"
    public static let noNight = "Garmin sleep and recovery"
    public static let emptyTitle = "No sleep or recovery data yet"
    public static let emptyHint = "Data appears here after a Garmin sync."
    public static let noSleep = "No sleep record from Garmin yet."
    public static let patterns =
        "Sleep and training load are shown side by side under Trends. Patterns there are correlations, not causes."
    public static let todayNote = "Latest value Garmin has provided for each metric, with its date."
    public static let comparisonNote = "Shown side by side for comparison; it does not show cause and effect."
    public static let unavailableTitle = "Not provided by the Garmin Personal API"
    /// `GARMIN_METRICS.unavailable` of the web app.
    public static let unavailable = ["Training readiness", "Recovery time", "Training status"]
    public static let closing =
        "Dates are Garmin's calendar dates (a night belongs to its wake-up date). Trends only; not a medical assessment."

    /// Neither a night nor a single metric.
    public let isEmpty: Bool
    /// "Night of Mon 7 → Tue 8 Dec · Garmin".
    public let subtitle: String
    public let sleep: RecoverySleepBlock?
    public let hrv: RecoveryHRVBlock
    public let tiles: [RecoveryTile]
    public let today: [RecoveryTodayRow]
    /// "Thu, Nov 24 to Wed, Dec 23. A day without data is a gap, not zero."
    public let trendsNote: String
    /// Every trend but training load, which has its own view.
    public let trends: [RecoveryTrend]

    public init(_ view: RecoveryViewData) {
        isEmpty = view.latestSleep == nil && view.latest.isEmpty
        let night = view.latestSleep?.calendarDate
        subtitle =
            view.latestSleep.map {
                let line = RecoveryText.nightRange(
                    wakeDate: $0.calendarDate, start: $0.sleepStart,
                    startOffsetMinutes: $0.extraMetrics.utcOffsetStartMin)
                return "\(line) · Garmin"
            } ?? Self.noNight
        sleep = view.latestSleep.map { RecoverySleepBlock($0, view: view) }
        hrv = RecoveryHRVBlock(view, night: night)
        tiles = RecoveryTile.all(view, night: night)
        today = RecoveryTodayRow.all(view)
        trendsNote =
            "\(RecoveryText.day(view.from)) to \(RecoveryText.day(view.to)). A day without data is a gap, not zero."
        trends = Self.trends(view)
    }

    private static func trends(_ view: RecoveryViewData) -> [RecoveryTrend] {
        func series(_ metric: WellnessMetric) -> [RecoveryDayPoint] {
            RecoverySeries.daily(
                view.rows.filter { $0.metricKey == metric.rawValue }.map { (date: $0.calendarDate, value: $0.value) },
                from: view.from, to: view.to)
        }
        func trend(
            _ title: String, _ metric: WellnessMetric, unit: String = "", band: ClosedRange<Double>? = nil
        ) -> RecoveryTrend {
            RecoveryTrend(id: metric.rawValue, title: title, unit: unit, points: series(metric), band: band)
        }
        let hours = RecoverySeries.daily(
            view.sleeps.map { (date: $0.calendarDate, value: $0.totalSleepS.map { $0 / 3600 }) },
            from: view.from, to: view.to)
        let baseline = RecoverySeries.band(
            low: view.latest(.hrvBaselineBalancedLow)?.value, high: view.latest(.hrvBaselineBalancedUpper)?.value)
        return [
            RecoveryTrend(id: "sleep.duration", title: "Sleep duration", unit: "h", decimals: 1, points: hours),
            trend("Garmin sleep score", .sleepScore),
            trend("HRV overnight average (Garmin)", .hrvOvernightAvg, unit: "ms", band: baseline),
            trend("Resting heart rate", .restingHeartRate, unit: "bpm"),
            trend("Garmin Body Battery at wake", .bodyBatteryAtWake),
            trend("Average stress (Garmin)", .stressAvg),
        ]
    }
}
