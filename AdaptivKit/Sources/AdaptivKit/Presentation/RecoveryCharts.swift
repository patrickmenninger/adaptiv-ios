import Foundation

// The daily series of Recovery and what each chart writes about them. A day without data is nil,
// which is a gap, never 0.

public struct RecoveryDayPoint: Sendable, Equatable {
    public let date: CalendarDate
    public let value: Double?
}

public struct RecoveryCoverage: Sendable, Equatable {
    /// Calculated; nil with no data.
    public let average: Double?
    public let daysWithData: Int
    public let days: Int

    /// "13 of 30 days with data".
    public var text: String { "\(daysWithData) of \(days) days with data" }
}

/// One day of a chart. `position` is its place in the range, from 0.
public struct RecoveryPlotPoint: Sendable, Equatable {
    public let position: Int
    public let value: Double
}

public struct RecoveryTick: Sendable, Equatable {
    public let position: Int
    public let label: String
}

public enum RecoverySeries {
    /// One entry per calendar date from `from` to `to`.
    public static func daily(
        _ values: [(date: CalendarDate, value: Double?)], from: CalendarDate, to: CalendarDate
    ) -> [RecoveryDayPoint] {
        var byDate: [CalendarDate: Double] = [:]
        for entry in values {
            byDate[entry.date] = entry.value.flatMap { $0.isFinite ? $0 : nil }
        }
        var series: [RecoveryDayPoint] = []
        var date = from
        while date <= to && series.count < 4000 {
            series.append(RecoveryDayPoint(date: date, value: byDate[date]))
            guard let next = try? CalendarMath.addDays(date, 1) else { break }
            date = next
        }
        return series
    }

    public static func coverage(_ series: [RecoveryDayPoint]) -> RecoveryCoverage {
        let values = series.compactMap(\.value)
        return RecoveryCoverage(
            average: values.isEmpty ? nil : values.reduce(0, +) / Double(values.count),
            daysWithData: values.count, days: series.count)
    }

    /// The runs of days with data. A line is drawn within a run only, so that a gap breaks it.
    public static func runs(_ series: [RecoveryDayPoint]) -> [[RecoveryPlotPoint]] {
        var runs: [[RecoveryPlotPoint]] = []
        var run: [RecoveryPlotPoint] = []
        for (position, point) in series.enumerated() {
            if let value = point.value {
                run.append(RecoveryPlotPoint(position: position, value: value))
            } else if !run.isEmpty {
                runs.append(run)
                run = []
            }
        }
        if !run.isEmpty { runs.append(run) }
        return runs
    }

    /// The first, middle and last day.
    static func ticks(_ dates: [CalendarDate]) -> [RecoveryTick] {
        guard !dates.isEmpty else { return [] }
        let last = dates.count - 1
        var positions = [0]
        for position in [last / 2, last] where !positions.contains(position) { positions.append(position) }
        return positions.map {
            RecoveryTick(position: $0, label: RecoveryText.day(dates[$0], withWeekday: false))
        }
    }

    /// The day nearest to a place on the x axis.
    static func position(nearest x: Double, count: Int) -> Int? {
        guard count > 0, x.isFinite else { return nil }
        return Int(min(max(x.rounded(), 0), Double(count - 1)))
    }

    /// Garmin's balanced range; nil unless both ends are there and in order.
    static func band(low: Double?, high: Double?) -> ClosedRange<Double>? {
        guard let low, let high, low.isFinite, high.isFinite, low <= high else { return nil }
        return low...high
    }
}

/// One trend line with its texts.
public struct RecoveryTrend: Sendable, Equatable, Identifiable {
    public static let bandNote = "Shaded band: Garmin baseline (balanced range, latest)."

    public let id: String
    public let title: String
    public let unit: String
    public let decimals: Int
    public let points: [RecoveryDayPoint]
    public let coverage: RecoveryCoverage
    public let band: ClosedRange<Double>?

    init(
        id: String, title: String, unit: String, decimals: Int = 0, points: [RecoveryDayPoint],
        band: ClosedRange<Double>? = nil
    ) {
        self.id = id
        self.title = title
        self.unit = unit
        self.decimals = decimals
        self.points = points
        coverage = RecoverySeries.coverage(points)
        self.band = band
    }

    public var hasData: Bool { coverage.average != nil }
    public var runs: [[RecoveryPlotPoint]] { RecoverySeries.runs(points) }
    public var ticks: [RecoveryTick] { RecoverySeries.ticks(points.map(\.date)) }
    public var emptyText: String { "No data in this range (\(coverage.text))." }

    private func number(_ value: Double) -> String { RecoveryText.fixed(value, decimals: decimals) }

    private func withUnit(_ value: Double) -> String {
        unit.isEmpty ? number(value) : "\(number(value)) \(unit)"
    }

    /// "Average (calculated): 74 ms · 13 of 30 days with data"; nil with no data.
    public var averageText: String? {
        coverage.average.map { "Average (calculated): \(withUnit($0)) · \(coverage.text)" }
    }

    public var dataMin: Double? { points.compactMap(\.value).min() }
    public var dataMax: Double? { points.compactMap(\.value).max() }
    public var maxText: String? { dataMax.map(number) }

    /// Left out when it would sit on the maximum.
    public var minText: String? {
        guard let dataMin, let dataMax else { return nil }
        let span = valueSpan
        // As in the web app: more than 12 of its 84 units apart.
        guard (dataMax - dataMin) / (span.upperBound - span.lowerBound) * 84 > 12 else { return nil }
        return number(dataMin)
    }

    /// The data and the band together, never of zero height.
    private var valueSpan: ClosedRange<Double> {
        var low = dataMin ?? 0
        var high = dataMax ?? 0
        if let band {
            low = min(low, band.lowerBound)
            high = max(high, band.upperBound)
        }
        if low == high {
            let pad = max(1, abs(low) * 0.05)
            low -= pad
            high += pad
        }
        return low...high
    }

    /// The y axis, with a margin of 8 to 84 as in the web app.
    public var domain: ClosedRange<Double> {
        let span = valueSpan
        let pad = (span.upperBound - span.lowerBound) * 8 / 84
        return (span.lowerBound - pad)...(span.upperBound + pad)
    }

    public var summary: String {
        guard let average = coverage.average, let dataMin, let dataMax else { return "\(title): \(emptyText)" }
        let base =
            "\(title), daily: min \(number(dataMin)), max \(number(dataMax)), "
            + "average \(withUnit(average)), \(coverage.text)"
        return band == nil ? base : base + ". Shaded band is the Garmin baseline"
    }

    public func position(nearest x: Double) -> Int? {
        RecoverySeries.position(nearest: x, count: points.count)
    }

    /// "Thu, Dec 3 · 7.3 h", or "Thu, Dec 3 · No data".
    public func tip(at position: Int) -> String? {
        guard points.indices.contains(position) else { return nil }
        let point = points[position]
        return "\(RecoveryText.day(point.date)) · \(point.value.map(withUnit) ?? "No data")"
    }
}

/// Training load per day, as bars. A day without a load has no bar.
public struct RecoveryLoadChart: Sendable, Equatable {
    public static let title = "Training load"
    public static let failedText = "Training load could not be loaded."

    public let days: [RecoveryGarminViewData.Day]

    public init(_ view: RecoveryGarminViewData) {
        days = view.load
    }

    private var loads: [Double] { days.compactMap(\.value) }
    private var activities: Int { days.reduce(0) { $0 + $1.count } }
    private var coverage: String { "\(loads.count) of \(days.count) days with training load" }
    private var activityText: String { Self.activities(activities) }

    private static func activities(_ count: Int) -> String {
        "\(count) activit\(count == 1 ? "y" : "ies")"
    }

    public var hasData: Bool { !loads.isEmpty }
    public var emptyText: String { "No training load in this range (\(coverage); \(activityText))." }
    public var caption: String { "Daily sum (calculated from Garmin training load) · \(coverage)" }
    public var maxText: String? { loads.max().map(RecoveryText.rounded) }

    /// Room above the highest bar for its number.
    public var domain: ClosedRange<Double> {
        let top = loads.max() ?? 0
        return 0...(top > 0 ? top * 100 / 88 : 1)
    }

    /// The bars' heights. A stored 0 still shows as a sliver, so that it differs from no load.
    public var bars: [RecoveryPlotPoint] {
        let floor = domain.upperBound / 100
        return days.enumerated().compactMap { position, day in
            day.value.map { RecoveryPlotPoint(position: position, value: max($0, floor)) }
        }
    }

    public var ticks: [RecoveryTick] { RecoverySeries.ticks(days.map(\.date)) }

    public var summary: String {
        guard let maxText else { return "\(Self.title): \(emptyText)" }
        return "\(Self.title), daily: max \(maxText), \(coverage), \(activityText)"
    }

    public func position(nearest x: Double) -> Int? {
        RecoverySeries.position(nearest: x, count: days.count)
    }

    /// "Thu, Dec 3 · 1 activity · 82".
    public func tip(at position: Int) -> String? {
        guard days.indices.contains(position) else { return nil }
        let day = days[position]
        let value = day.value.map(RecoveryText.rounded) ?? "No data"
        return "\(RecoveryText.day(day.date)) · \(Self.activities(day.count)) · \(value)"
    }
}
