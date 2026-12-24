import Foundation

/// Bars or points side by side, the last one being this workout or this week.
public struct ColumnGraph: Sendable, Equatable {
    public struct Column: Sendable, Equatable, Identifiable {
        public let id: Int
        /// "18 Nov", "Today" or "Now".
        public let label: String
        public let value: String
        /// 0 to 1: bars of the highest, points between the lowest and the highest.
        public let height: Double
        public let isLast: Bool
    }

    public let title: String
    /// "last 6 times".
    public let period: String
    public let value: String
    public let unit: String
    /// "455 kg less than last time"; nil for the first.
    public let change: String?
    public let columns: [Column]
    public let isLine: Bool
    public let note: String?

    static func columns(
        _ values: [Double], labels: [String], texts: [String], isLine: Bool, isInverted: Bool = false
    ) -> [Column] {
        let (low, high) = (values.min() ?? 0, values.max() ?? 0)
        return values.enumerated().map { index, value in
            let height: Double
            if isLine {
                let part = high > low ? (value - low) / (high - low) : 0.5
                height = isInverted ? 1 - part : part
            } else {
                height = high > 0 ? value / high : 0
            }
            return Column(
                id: index, label: labels[index], value: texts[index], height: height, isLast: index == values.count - 1)
        }
    }
}

/// "Barbell row", its bar and "2,240 kg".
public struct AmountBar: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let value: String
    /// Of the largest, 0 to 1.
    public let part: Double

    public init(id: String, name: String, value: String, part: Double) {
        self.id = id
        self.name = name
        self.value = value
        self.part = part
    }
}

public struct StrengthInsights: Sendable, Equatable {
    public let volume: ColumnGraph?
    public let byExercise: [AmountBar]
    /// "Pull-ups use body weight, so they add no volume."
    public let bodyWeightNote: String?

    init(_ view: FinishedStrengthView, now: Date) {
        let unit = view.units.weight
        let nameOf = FinishedWorkout.names(view.exercises)
        let volumes = view.insights?.volumes ?? []
        if let last = volumes.last {
            let text = StepItem.split(UnitFormat.formatVolume(last.volumeKg, unit), label: "")
            let change = volumes.dropLast().last.map { before -> String in
                let difference = last.volumeKg - before.volumeKg
                let amount = UnitFormat.formatVolume(abs(difference), unit)
                return abs(difference) < 0.5
                    ? "the same as last time" : "\(amount) \(difference > 0 ? "more" : "less") than last time"
            }
            volume = ColumnGraph(
                title: "Volume", period: volumes.count > 1 ? "last \(volumes.count) times" : "first time",
                value: text.value, unit: text.unit ?? "", change: change,
                columns: ColumnGraph.columns(
                    volumes.map(\.volumeKg), labels: FinishedDates.labels(volumes.map(\.date), view.timezone, now),
                    texts: volumes.map { StepItem.split(UnitFormat.formatVolume($0.volumeKg, unit), label: "").value },
                    isLine: false),
                isLine: false, note: nil)
        } else {
            volume = nil
        }
        let rows = (view.totals?.byExercise ?? []).filter { ($0.volumeKg ?? 0) > 0 }
            .sorted { ($0.volumeKg ?? 0) > ($1.volumeKg ?? 0) }
        let most = rows.first?.volumeKg ?? 0
        byExercise = rows.map { row in
            AmountBar(
                id: row.exerciseId.wire, name: nameOf(row.exerciseId),
                value: UnitFormat.formatVolume(row.volumeKg ?? 0, unit), part: most > 0 ? (row.volumeKg ?? 0) / most : 0)
        }
        let light = (view.totals?.byExercise ?? []).filter { $0.volumeKg == nil }.map { nameOf($0.exerciseId) }
        bodyWeightNote =
            light.isEmpty
            ? nil
            : "\(light.joined(separator: ", ")) \(light.count == 1 ? "was" : "were") logged without a weight, so "
                + "\(light.count == 1 ? "it adds" : "they add") no volume."
    }
}

public struct CardioInsights: Sendable, Equatable {
    public struct Best: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let value: String
        public let isNew: Bool
        /// "Best 24:51".
        public let best: String
    }

    /// Efforts within the target, of those that had one.
    public let onTarget: (done: Int, of: Int)?
    /// "efforts at 4:50–5:00 /km".
    public let target: String?
    public let efforts: ColumnGraph?
    public let best: [Best]
    public let distance: ColumnGraph?

    public static func == (a: Self, b: Self) -> Bool {
        a.onTarget?.done == b.onTarget?.done && a.onTarget?.of == b.onTarget?.of && a.target == b.target
            && a.efforts == b.efforts && a.best == b.best && a.distance == b.distance
    }

    init(_ view: FinishedCardioView, now: Date) {
        let sport = view.plan?.sport?.rawValue
        let pace = view.units.pace.forSport(sport)
        if case .matched(let matched) = view.reps {
            let judged = matched.reps.filter { $0.miss != nil }
            onTarget = judged.isEmpty ? nil : (judged.filter { $0.miss == false }.count, judged.count)
            target = matched.targetLabel.map {
                let (low, high) = (UnitFormat.paceToInput($0.low, pace), UnitFormat.paceToInput($0.high, pace))
                return "efforts at \(low == high ? low : "\(low)–\(high)") /\(pace.rawValue)"
            }
        } else {
            (onTarget, target) = (nil, nil)
        }
        efforts = view.insights.flatMap {
            Self.efforts($0.efforts, sport: sport, pace: pace, timezone: view.timezone, now: now)
        }
        best = (view.insights?.best ?? []).compactMap { item in
            guard let key = item.key.value else { return nil }
            return Best(
                id: key.rawValue, name: RecordFormat.label(key), value: RecordFormat.formatEffort(key, item.value),
                isNew: item.isNew, best: "Best \(RecordFormat.formatEffort(key, item.best))")
        }
        let weeks = view.insights?.weeks ?? []
        if let last = weeks.last, weeks.contains(where: { $0.distanceM > 0 }) {
            let unit = view.units.distance
            func text(_ metres: Double) -> LabelledValue {
                StepItem.split(UnitFormat.formatSportDistance(metres, sport: sport, unit), label: "")
            }
            distance = ColumnGraph(
                title: "Distance", period: "last \(weeks.count) weeks", value: text(last.distanceM).value,
                unit: text(last.distanceM).unit ?? "", change: "this week",
                columns: ColumnGraph.columns(
                    weeks.map(\.distanceM),
                    labels: weeks.enumerated().map { $0.offset == weeks.count - 1 ? "Now" : HomeText.dayMonth($0.element.weekStart) },
                    texts: weeks.map { text($0.distanceM).value }, isLine: false),
                isLine: false, note: nil)
        } else {
            distance = nil
        }
    }

    /// By watts on the bike, by pace for a run or a swim, else by heart rate.
    private static func efforts(
        _ all: [FinishedCardioView.Insights.Effort], sport: String?, pace: PaceUnit, timezone: String, now: Date
    ) -> ColumnGraph? {
        let isPace = sport == Sport.run.rawValue || sport == Sport.swim.rawValue
        func value(_ effort: FinishedCardioView.Insights.Effort) -> Double? {
            isPace ? effort.paceSPerKm : sport == Sport.bike.rawValue ? effort.powerW : effort.hrBpm
        }
        // Only when this workout has a value: the last point is always today's.
        guard let last = all.last.flatMap(value) else { return nil }
        let known = all.filter { value($0) != nil }
        let values = known.compactMap(value)
        func text(_ value: Double) -> String {
            isPace ? UnitFormat.paceToInput(value, pace) : JSNumber.string(JSNumber.round(value))
        }
        let unit = isPace ? "/\(pace.rawValue)" : sport == Sport.bike.rawValue ? "W" : "bpm"
        let change = values.dropLast().last.map { before -> String in
            if text(before) == text(last) { return "the same as last time" }
            if isPace {
                let seconds = Int((abs(last - before) * pace.metres / 1000).rounded())
                return "\(max(1, seconds)) s \(last < before ? "faster" : "slower") than last time"
            }
            let amount = JSNumber.string(JSNumber.round(abs(last - before)))
            return "\(amount) \(unit) \(last > before ? "more" : "less") than last time"
        }
        return ColumnGraph(
            title: isPace ? "Effort pace" : sport == Sport.bike.rawValue ? "Effort power" : "Effort heart rate",
            period: known.count > 1 ? "last \(known.count) times" : "first time", value: text(last), unit: unit,
            change: change,
            columns: ColumnGraph.columns(
                values, labels: FinishedDates.labels(known.map(\.date), timezone, now), texts: values.map(text),
                isLine: true, isInverted: isPace),
            isLine: true, note: isPace ? "Average pace of the efforts. Higher is faster." : nil)
    }
}

enum FinishedDates {
    /// "18 Nov", and "Today" for the last when it is today.
    static func labels(_ dates: [CalendarDate], _ timezone: String, _ now: Date) -> [String] {
        let today = DateText.today(in: timezone, now: now)
        return dates.enumerated().map { index, date in
            index == dates.count - 1 && date == today ? "Today" : HomeText.dayMonth(date)
        }
    }
}

/// A record that deserves a screen of its own: a one rep max, or any run, ride or swim.
public struct RecordMoment: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    /// "One rep max".
    public let kind: String?
    /// Counted up from the last best to the new one.
    public let from: Double
    public let to: Double
    /// "8 seconds faster", or "Your first 10K time".
    public let gain: String
    /// "Your best was 7:58".
    public let previous: String?
    private let effort: EffortKey?
    private let weight: WeightUnit?

    /// The number at some point of the count.
    public func text(_ value: Double) -> String {
        if let effort { return RecordFormat.formatEffort(effort, value) }
        return UnitFormat.formatWeight((value * 2).rounded() / 2, weight ?? .kg)
    }

    static func all(_ records: [NewStrengthRecord], nameOf: (UUID) -> String, unit: WeightUnit) -> [RecordMoment] {
        records.filter { $0.kind == .known(.oneRepMax) }.map { record in
            let before = record.previous?.weightKg
            return RecordMoment(
                id: "\(record.exerciseId.wire):max", name: nameOf(record.exerciseId), kind: "One rep max",
                from: before ?? record.weightKg, to: record.weightKg,
                gain: before.map { "\(UnitFormat.formatWeight(record.weightKg - $0, unit)) more" }
                    ?? "Your first one rep max",
                previous: before.map { "Your best was \(UnitFormat.formatWeight($0, unit))" }, effort: nil, weight: unit)
        }
    }

    static func all(_ records: [NewCardioRecord]) -> [RecordMoment] {
        records.compactMap { record in
            guard let key = record.key.value else { return nil }
            let name = RecordFormat.label(key)
            let isPower = key.rawValue.hasPrefix("bike_power")
            let gain = record.previous.map { before -> String in
                let difference = abs(record.value - before)
                if isPower { return "\(JSNumber.string(JSNumber.round(difference))) W more" }
                let seconds = max(1, Int(difference.rounded()))
                return seconds < 60
                    ? "\(seconds) \(seconds == 1 ? "second" : "seconds") faster"
                    : "\(DurationText.format(seconds: Double(seconds))) faster"
            }
            return RecordMoment(
                id: key.rawValue, name: name, kind: nil, from: record.previous ?? record.value, to: record.value,
                gain: gain ?? "Your first \(name)",
                previous: record.previous.map { "Your best was \(RecordFormat.formatEffort(key, $0))" }, effort: key,
                weight: nil)
        }
    }
}
