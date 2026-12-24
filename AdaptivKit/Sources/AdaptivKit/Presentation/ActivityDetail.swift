import Foundation

/// The activity page, worked out once per loaded answer: the web app's `activities/[id]/page.tsx`.
///
/// Garmin activity data, so it is only kept in memory (rule P34-2).
public struct ActivityDetail: Sendable, Equatable {
    /// The answer itself, for what the page does with the activity (its link and review actions).
    public let view: ActivityViewData
    /// Garmin's name, or the sport.
    public let title: String
    /// Date, time and the timezone they are in.
    public let subtitle: String
    public let sport: String
    /// The app's workout type of Garmin's sport.
    public let type: String
    /// Calculated by Adaptiv. Empty when none were set, and when they could not be read.
    public let newRecords: [RecordLine]
    public let garmin: GarminDetailContent
    public let linking: ActivityLinkState

    public init(_ view: ActivityViewData, now: Date = Date()) {
        self.view = view
        let activity = view.activity
        sport = ActivityText.sportLabel(activity.sport)
        type = ActivityText.workoutType(activity.sport)
        title = view.name ?? sport
        let when = DateText.formatDateTime(activity.startTime.date, timeZone: view.timezone, now: now)
        subtitle = when.map { "\($0) (\(view.timezone))" } ?? view.timezone
        newRecords = RecordFormat.newCardioLines(view.newRecords ?? [])
        linking = ActivityLinkState(view, now: now)
        garmin = GarminDetailContent(
            activity: activity, samples: view.samples, distanceUnit: view.units.distance,
            paceUnit: view.units.pace)
    }

    public var newRecordsTitle: String { newRecords.count == 1 ? "New record" : "New records" }
}

/// Garmin's stats, scores, zones, strength sets, charts and laps of one activity: the web app's
/// `garmin-details.tsx`, plus the laps. A value Garmin did not report is left out or a dash, never 0.
public struct GarminDetailContent: Sendable, Equatable {
    public struct Metric: Sendable, Equatable, Identifiable {
        public let label: String
        public let value: String
        public var id: String { label }

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public struct Zone: Sendable, Equatable, Identifiable {
        /// 1 to 5.
        public let id: Int
        /// Time in the zone, or "—".
        public let time: String
        /// Of the longest zone, 0 to 1.
        public let fraction: Double
    }

    public struct StrengthSet: Sendable, Equatable, Identifiable {
        public let id: Int
        public let name: String
        /// Sets and reps; empty with neither.
        public let detail: String
    }

    public struct Lap: Sendable, Equatable, Identifiable {
        public let id: Int
        public let title: String
        public let distance: String
        public let time: String
        /// Pace for a run, speed otherwise.
        public let speed: String
        public let heartRate: String
        /// Nil when no lap of the activity has power.
        public let power: String?
    }

    public let route: RouteGeo?
    public let metrics: [Metric]
    /// Garmin's training effect and load.
    public let scores: [Metric]
    /// All five, or none when Garmin gave no zone.
    public let zones: [Zone]
    /// The four numbers on top: average and highest heart rate, calories and training load.
    public let top: [LabelledValue]
    /// What the workout did, as Garmin rates it.
    public let effect: [Metric]
    /// The other values.
    public let more: [Metric]
    public let strengthSets: [StrengthSet]
    /// False: the activity's file has not been imported.
    public let hasSamples: Bool
    public let charts: [ActivityChartData]
    /// Empty both when the file has no laps and when they were not read: neither has a lap to show.
    public let laps: [Lap]
    /// "Pace (calculated)" or "Avg speed".
    public let lapSpeedLabel: String

    public init(
        activity: GarminActivity, samples: ActivitySamples?, distanceUnit: DistanceUnit, paceUnit: PaceUnit
    ) {
        route = samples.flatMap(RouteGeo.init(samples:))
        metrics = Self.metrics(activity, distanceUnit: distanceUnit, paceUnit: paceUnit)
        scores = Self.scores(activity)
        let named: [(metric: Metric, label: String)] =
            metrics.compactMap { metric in
                [("Avg HR", "average"), ("Max HR", "highest"), ("Calories", "calories")]
                    .first { $0.0 == metric.label }.map { (metric, $0.1) }
            } + scores.filter { $0.label == "Garmin training load" }.map { ($0, "training load") }
        top = named.map { StepItem.split($0.metric.value, label: $0.label) }
        more = metrics.filter { metric in !named.contains { $0.metric == metric } }
        effect = scores.filter { $0.label != "Garmin training load" }.map {
            Metric(
                label: $0.label.hasSuffix("anaerobic") ? "Anaerobic training effect" : "Aerobic training effect",
                value: $0.value)
        }
        zones = Self.zones(activity.extraMetrics.hrTimeInZones)
        strengthSets = Self.strengthSets(activity.extraMetrics.summarizedExerciseSets ?? [])
        hasSamples = samples != nil
        charts = samples.map { ActivityChartData.charts($0, sport: activity.sport, paceUnit: paceUnit) } ?? []
        lapSpeedLabel = ActivityFormat.isRunning(activity.sport) ? "Pace (calculated)" : "Avg speed"
        laps = Self.laps(
            samples?.laps ?? [], sport: activity.sport, distanceUnit: distanceUnit, paceUnit: paceUnit)
    }

    private static func whole(_ value: Double) -> String {
        JSNumber.string(JSNumber.round(value))
    }

    private static func duration(_ seconds: Double) -> String {
        DurationText.format(seconds: JSNumber.round(seconds))
    }

    private static func metrics(
        _ activity: GarminActivity, distanceUnit: DistanceUnit, paceUnit: PaceUnit
    ) -> [Metric] {
        let sport = activity.sport
        let running = ActivityFormat.isRunning(sport)
        // Garmin reports distance 0 for strength and HIIT: nothing to show, so no distance and no speed.
        let hasDistance = activity.distanceM != 0
        let speed =
            running
            ? ActivityFormat.formatPace(ActivityFormat.paceSPerKm(activity.avgSpeedMps), paceUnit)
            : ActivityFormat.formatSpeed(
                activity.avgSpeedMps, ActivityFormat.activityDistanceUnit(sport, distanceUnit))
        let distance = activity.distanceM.map {
            ActivityFormat.formatActivityDistance(JSNumber.round($0), typeKey: sport, distanceUnit)
        }
        let all: [(String, String?)] = [
            ("Duration", activity.durationS.map(duration)),
            ("Moving time", activity.movingDurationS.map(duration)),
            ("Distance", hasDistance ? distance : nil),
            (running ? "Avg pace (calculated)" : "Avg speed", hasDistance ? speed : nil),
            ("Avg HR", activity.avgHrBpm.map { "\(whole($0)) bpm" }),
            ("Max HR", activity.maxHrBpm.map { "\(whole($0)) bpm" }),
            ("Avg power", activity.avgPowerW.map { "\(whole($0)) W" }),
            ("Normalized power", activity.normalizedPowerW.map { "\(whole($0)) W" }),
            (
                "Avg cadence",
                ActivityFormat.formatCadence(activity.avgCadence, field: activity.extraMetrics.avgCadenceField)
            ),
            ("Elevation gain", activity.elevationGainM.map { "\(whole($0)) m" }),
            ("Elevation loss", activity.elevationLossM.map { "\(whole($0)) m" }),
            ("Calories", activity.caloriesKcal.map { "\(whole($0)) kcal" }),
        ]
        return all.compactMap { label, value in value.map { Metric(label: label, value: $0) } }
    }

    private static func scores(_ activity: GarminActivity) -> [Metric] {
        let all: [(String, String?)] = [
            ("Garmin Training Effect: aerobic", ActivityFormat.formatTrainingEffect(activity.aerobicTe)),
            ("Garmin Training Effect: anaerobic", ActivityFormat.formatTrainingEffect(activity.anaerobicTe)),
            ("Garmin training load", activity.trainingLoad.map(whole)),
        ]
        return all.compactMap { label, value in value.map { Metric(label: label, value: $0) } }
    }

    private static func zones(_ seconds: [Double?]) -> [Zone] {
        guard seconds.contains(where: { $0 != nil }) else { return [] }
        let longest = seconds.compactMap { $0 }.max() ?? 0
        return seconds.enumerated().map { index, value in
            Zone(
                id: index + 1, time: value.map(duration) ?? "—",
                fraction: longest > 0 ? (value ?? 0) / longest : 0)
        }
    }

    private static func strengthSets(_ sets: [ActivityExtras.ExerciseSet]) -> [StrengthSet] {
        sets.enumerated().map { index, set in
            var category = set.category ?? "UNKNOWN"
            if category == "UNKNOWN" { category = "UNSPECIFIED_EXERCISE" }
            let name = category.split(separator: "_", omittingEmptySubsequences: false)
                .map { $0.prefix(1) + $0.dropFirst().lowercased() }
                .joined(separator: " ")
            let detail = [
                set.sets.map { "\(JSNumber.string($0)) sets" },
                set.reps.map { "\(JSNumber.string($0)) reps" },
            ].compactMap { $0 }.joined(separator: " · ")
            return StrengthSet(id: index, name: name, detail: detail)
        }
    }

    private static func laps(
        _ laps: [ActivityLap], sport: String?, distanceUnit: DistanceUnit, paceUnit: PaceUnit
    ) -> [Lap] {
        let running = ActivityFormat.isRunning(sport)
        let speedUnit = ActivityFormat.activityDistanceUnit(sport, distanceUnit)
        let hasPower = laps.contains { $0.avgPowerW != nil }
        return laps.enumerated().map { offset, lap in
            let speed =
                running
                ? ActivityFormat.formatPace(ActivityFormat.paceSPerKm(lap.avgSpeedMps), paceUnit)
                : ActivityFormat.formatSpeed(lap.avgSpeedMps, speedUnit)
            let distance = lap.distanceM.map {
                ActivityFormat.formatActivityDistance(JSNumber.round($0), typeKey: sport, distanceUnit)
            }
            return Lap(
                id: offset, title: "Lap \(lap.index + 1)", distance: distance ?? "—",
                // The timer leaves pauses out, as Garmin's own lap time does.
                time: (lap.timerS ?? lap.elapsedS).map(duration) ?? "—",
                speed: speed ?? "—",
                heartRate: lap.avgHrBpm.map { "\(whole($0)) bpm" } ?? "—",
                power: hasPower ? lap.avgPowerW.map { "\(whole($0)) W" } ?? "—" : nil)
        }
    }
}

/// One chart of the activity page, ready to draw.
public struct ActivityChartData: Sendable, Equatable, Identifiable {
    /// The most points a chart draws; a longer recording is thinned to its highs and lows.
    static let maxDrawnPoints = 800

    public let title: String
    public let note: String?
    /// Higher values are drawn lower (pace).
    public let isInverted: Bool
    /// The line's points; the gaps are those of the recording.
    public let series: ActivityChart.Series
    /// The spoken summary.
    public let summary: String
    /// Every sample, for reading a moment.
    public let t: [Double]
    public let values: [Double?]
    let kind: ActivityChart.ValueKind
    let tipUnit: String

    public var id: String { title }

    /// The value written at the top of the plot, and the one at the bottom (nil for a flat line).
    public var topLabel: String {
        ActivityChart.formatValue(isInverted ? series.min : series.max, kind: kind)
    }

    public var bottomLabel: String? {
        series.min == series.max
            ? nil : ActivityChart.formatValue(isInverted ? series.max : series.min, kind: kind)
    }

    /// The sample closest in time; the earlier one of two equally close.
    public func nearestIndex(t moment: Double) -> Int? {
        let count = Swift.min(t.count, values.count)
        guard count > 0, moment.isFinite else { return nil }
        var low = 0
        var high = count - 1
        while low < high {
            let middle = (low + high) / 2
            if t[middle] < moment { low = middle + 1 } else { high = middle }
        }
        return low > 0 && moment - t[low - 1] <= t[low] - moment ? low - 1 : low
    }

    /// "12:30 · 148 bpm", or "0:15 · No data" in a gap.
    public func tip(at index: Int) -> String? {
        guard index >= 0, index < t.count, index < values.count else { return nil }
        let tip = ActivityChart.sampleTip(
            elapsedS: t[index] - t[0], value: values[index], kind: kind, unit: tipUnit)
        return tip.label.isEmpty ? "\(tip.time) · \(tip.value)" : "\(tip.time) · \(tip.value) \(tip.label)"
    }

    private init?(
        title: String, note: String? = nil, unit: String, tipUnit: String? = nil,
        kind: ActivityChart.ValueKind = .number, isInverted: Bool = false, t: [Double], values: [Double?]
    ) {
        guard let series = ActivityChart.series(t: t, values: values) else { return nil }
        self.title = title
        self.note = note
        self.isInverted = isInverted
        self.series = Self.thinned(series, to: Self.maxDrawnPoints)
        summary = ActivityChart.ariaSummary(
            label: title, unit: unit, min: series.min, max: series.max,
            durationS: (t.last ?? 0) - (t.first ?? 0))
        self.t = t
        self.values = values
        self.kind = kind
        self.tipUnit = tipUnit ?? unit
    }

    static func charts(_ samples: ActivitySamples, sport: String?, paceUnit: PaceUnit) -> [ActivityChartData] {
        let t = samples.t
        let running = ActivityFormat.isRunning(sport)
        let cadence = ActivityFormat.cadenceSeries(samples.cadence, running: running)
        var pace: ActivityChartData?
        if running {
            let values = samples.speedMps.map { speed in
                ActivityFormat.paceSPerKm(speed, minSpeedMps: ActivityFormat.paceChartMinSpeedMps)
                    .map { ActivityFormat.paceInUnit($0, paceUnit) }
            }
            let slowest = UnitFormat.formatPace(1000 / ActivityFormat.paceChartMinSpeedMps, paceUnit)
            pace = ActivityChartData(
                title: "Pace",
                note: "calculated from speed, faster is higher; walking and stops (slower than \(slowest)) left out",
                unit: "s per \(paceUnit.rawValue)", tipUnit: "/\(paceUnit.rawValue)", kind: .pace,
                isInverted: true, t: t, values: values)
        }
        return [
            ActivityChartData(title: "Heart rate", unit: "bpm", t: t, values: samples.hrBpm),
            pace,
            ActivityChartData(title: "Power", unit: "W", t: t, values: samples.powerW),
            ActivityChartData(title: "Altitude", unit: "m", t: t, values: samples.altitudeM),
            ActivityChartData(
                title: "Cadence",
                note: cadence.unit == "spm" ? "calculated, steps per minute" : "rpm as recorded",
                unit: cadence.unit, t: t, values: cadence.values),
        ].compactMap { $0 }
    }

    /// Keeps each gap, and of every stretch of points its first, lowest, highest and last.
    static func thinned(_ series: ActivityChart.Series, to limit: Int) -> ActivityChart.Series {
        let count = series.segments.reduce(0) { $0 + $1.count }
        guard count > limit else { return series }
        let size = Swift.max(1, (count * 4 + limit - 1) / limit)
        let segments = series.segments.map { segment -> [ActivityChart.Point] in
            stride(from: 0, to: segment.count, by: size).flatMap { start -> [ActivityChart.Point] in
                let chunk = segment[start..<Swift.min(start + size, segment.count)]
                let values = chunk.indices
                guard let low = values.min(by: { chunk[$0].value < chunk[$1].value }),
                    let high = values.max(by: { chunk[$0].value < chunk[$1].value })
                else { return [] }
                return Set([chunk.startIndex, low, high, chunk.endIndex - 1]).sorted().map { chunk[$0] }
            }
        }
        return ActivityChart.Series(
            segments: segments, min: series.min, max: series.max, ticks: series.ticks)
    }
}
