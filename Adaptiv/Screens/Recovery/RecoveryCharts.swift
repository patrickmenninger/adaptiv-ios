import AdaptivKit
import Charts
import SwiftUI

// The charts of Recovery. A day without data is a gap: the line breaks and there is no bar.

/// The day picked by a tap or a sideways drag.
private struct ChartTip: View {
    let text: String?

    var body: some View {
        // Always there, so that the plot does not move when a day is picked.
        Text(text ?? " ")
            .font(.app(.footnote, .semibold).monospacedDigit())
            .foregroundStyle(Theme.foreground)
    }
}

private struct ChartTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
    }
}

@MainActor private func caption(_ text: String) -> some View {
    Text(text)
        .font(.app(.caption))
        .foregroundStyle(Theme.muted)
}

private func dayDomain(_ count: Int) -> ClosedRange<Double> {
    -0.5...(Double(max(count, 1)) - 0.5)
}

/// The first, middle and last day under a chart.
@MainActor private func dayAxis(_ ticks: [RecoveryTick]) -> some AxisContent {
    AxisMarks(values: ticks.map { Double($0.position) }) { value in
        let position = value.as(Double.self).map { Int($0) }
        let anchor: UnitPoint =
            position == ticks.first?.position
            ? .topLeading : position == ticks.last?.position ? .topTrailing : .top
        AxisValueLabel(anchor: anchor) {
            if let tick = ticks.first(where: { $0.position == position }) {
                Text(tick.label)
            }
        }
    }
}

struct RecoveryTrendChart: View {
    let trend: RecoveryTrend
    @State private var selected: Int?
    @ScaledMetric private var height: CGFloat = 130

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ChartTitle(title: trend.title)
            if let average = trend.averageText {
                caption(average)
                ChartTip(text: selected.flatMap { trend.tip(at: $0) })
                plot
                    .frame(height: min(height, 200))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(trend.summary)
                    .accessibilityAddTraits(.isImage)
                if trend.band != nil {
                    caption(RecoveryTrend.bandNote)
                }
            } else {
                caption(trend.emptyText)
            }
        }
    }

    private var plot: some View {
        let runs = trend.runs
        let domain = trend.domain
        let highLow = extremes
        return Chart {
            bandMark
            RuleMark(y: .value("Base", domain.lowerBound))
                .foregroundStyle(Theme.line)
            ForEach(runs.indices, id: \.self) { run in
                marks(runs[run], run: run)
            }
            selectionMarks
        }
        .chartXScale(domain: dayDomain(trend.points.count))
        .chartYScale(domain: domain)
        .chartYAxis(.hidden)
        .chartXAxis { dayAxis(trend.ticks) }
        .chartLegend(.hidden)
        .chartPlotStyle { area in
            area.overlay { highLow }
        }
        .chartScrub(selected: $selected) { trend.position(nearest: $0) }
    }

    @ChartContentBuilder private var bandMark: some ChartContent {
        if let band = trend.band {
            RectangleMark(
                xStart: .value("Day", dayDomain(trend.points.count).lowerBound),
                xEnd: .value("Day", dayDomain(trend.points.count).upperBound),
                yStart: .value("Baseline low", band.lowerBound),
                yEnd: .value("Baseline high", band.upperBound)
            )
            .foregroundStyle(Theme.structureText.opacity(0.12))
        }
    }

    @ChartContentBuilder private func marks(_ points: [RecoveryPlotPoint], run: Int) -> some ChartContent {
        // A lone day draws no line.
        if points.count == 1 {
            PointMark(x: .value("Day", Double(points[0].position)), y: .value(trend.title, points[0].value))
                .symbolSize(14)
                .foregroundStyle(Theme.structureText)
        } else {
            ForEach(points.indices, id: \.self) { index in
                LineMark(
                    x: .value("Day", Double(points[index].position)),
                    y: .value(trend.title, points[index].value),
                    series: .value("Run", run)
                )
                .lineStyle(StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                .foregroundStyle(Theme.structureText)
            }
        }
    }

    @ChartContentBuilder private var selectionMarks: some ChartContent {
        if let selected, trend.points.indices.contains(selected) {
            RuleMark(x: .value("Day", Double(selected)))
                .foregroundStyle(Theme.muted2)
            if let value = trend.points[selected].value {
                PointMark(x: .value("Day", Double(selected)), y: .value(trend.title, value))
                    .symbolSize(40)
                    .foregroundStyle(Theme.structureText)
            }
        }
    }

    private var extremes: ChartExtremes {
        let domain = trend.domain
        let span = domain.upperBound - domain.lowerBound
        func fraction(_ value: Double?) -> Double? {
            value.map { (domain.upperBound - $0) / span }
        }
        return ChartExtremes(
            maxText: trend.maxText, maxFraction: fraction(trend.dataMax), minText: trend.minText,
            minFraction: fraction(trend.dataMin))
    }
}

/// The highest and lowest value, each written beside its height.
private struct ChartExtremes: View {
    let maxText: String?
    /// From the top, 0 to 1.
    let maxFraction: Double?
    let minText: String?
    let minFraction: Double?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                if let maxText, let maxFraction {
                    label(maxText)
                        .offset(y: max(0, geometry.size.height * maxFraction - 14))
                }
                if let minText, let minFraction {
                    label(minText)
                        .offset(y: min(geometry.size.height - 14, geometry.size.height * minFraction))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.app(.caption2))
            .foregroundStyle(Theme.muted)
    }
}

/// Training load, or why there is none to show. Its failure leaves the rest of the page.
struct RecoveryLoadSection: View {
    let model: RemoteViewModel<RecoveryGarminViewData>?

    var body: some View {
        if let value = model?.value {
            RecoveryLoadChartView(chart: RecoveryLoadChart(value))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ChartTitle(title: RecoveryLoadChart.title)
                if model?.state.error != nil {
                    caption(RecoveryLoadChart.failedText)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.cell)
                        .frame(height: 96)
                        .accessibilityLabel("Loading training load")
                }
            }
        }
    }
}

private struct RecoveryLoadChartView: View {
    let chart: RecoveryLoadChart
    @State private var selected: Int?
    @ScaledMetric private var height: CGFloat = 130

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ChartTitle(title: RecoveryLoadChart.title)
            if chart.hasData {
                caption(chart.caption)
                ChartTip(text: selected.flatMap { chart.tip(at: $0) })
                plot
                    .frame(height: min(height, 200))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(chart.summary)
                    .accessibilityAddTraits(.isImage)
            } else {
                caption(chart.emptyText)
            }
        }
    }

    private var plot: some View {
        let bars = chart.bars
        let top = chart.maxText ?? ""
        return Chart {
            RuleMark(y: .value("Base", 0.0))
                .foregroundStyle(Theme.line)
            ForEach(bars, id: \.position) { bar in
                RectangleMark(
                    xStart: .value("Day", Double(bar.position) - 0.35),
                    xEnd: .value("Day", Double(bar.position) + 0.35),
                    yStart: .value("Base", 0.0),
                    yEnd: .value("Load", bar.value)
                )
                .foregroundStyle(Theme.structureText.opacity(0.8))
            }
            if let selected, chart.days.indices.contains(selected) {
                RuleMark(x: .value("Day", Double(selected)))
                    .foregroundStyle(Theme.muted2)
            }
        }
        .chartXScale(domain: dayDomain(chart.days.count))
        .chartYScale(domain: chart.domain)
        .chartYAxis(.hidden)
        .chartXAxis { dayAxis(chart.ticks) }
        .chartLegend(.hidden)
        .chartPlotStyle { area in
            area.overlay(alignment: .topLeading) {
                Text(top)
                    .font(.app(.caption2))
                    .foregroundStyle(Theme.muted)
            }
        }
        .chartScrub(selected: $selected) { chart.position(nearest: $0) }
    }
}

/// Overnight HRV as bars from 0 on Garmin's baseline band, the newest day in full colour.
struct RecoveryHRVChart: View {
    let hrv: RecoveryHRVBlock
    @State private var selected: Int?
    @ScaledMetric private var height: CGFloat = 80

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ChartTip(text: selected.flatMap { hrv.tip(at: $0) })
            plot
                .frame(height: min(height, 140))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(hrv.summary)
                .accessibilityAddTraits(.isImage)
            days
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityHidden(true)
        }
    }

    private var plot: some View {
        let bars = hrv.bars
        return Chart {
            bandMark
            ForEach(bars, id: \.position) { bar in
                RectangleMark(
                    xStart: .value("Day", Double(bar.position) - 0.31),
                    xEnd: .value("Day", Double(bar.position) + 0.31),
                    yStart: .value("Base", 0.0),
                    yEnd: .value("HRV", bar.value)
                )
                .cornerRadius(3)
                .foregroundStyle(Theme.mHrv.opacity(bar.isLatest ? 1 : 0.6))
            }
            if let selected, hrv.points.indices.contains(selected) {
                RuleMark(x: .value("Day", Double(selected)))
                    .foregroundStyle(Theme.muted2)
            }
        }
        .chartXScale(domain: dayDomain(hrv.points.count))
        .chartYScale(domain: hrv.domain)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartScrub(selected: $selected) { hrv.position(nearest: $0) }
    }

    @ChartContentBuilder private var bandMark: some ChartContent {
        if let band = hrv.band {
            RectangleMark(
                xStart: .value("Day", dayDomain(hrv.points.count).lowerBound),
                xEnd: .value("Day", dayDomain(hrv.points.count).upperBound),
                yStart: .value("Baseline low", band.lowerBound),
                yEnd: .value("Baseline high", band.upperBound)
            )
            .foregroundStyle(Theme.soft2)
        }
    }

    /// Weekday initials for a week, else the first and last date.
    @ViewBuilder private var days: some View {
        if let initials = hrv.initials {
            HStack(spacing: 0) {
                ForEach(initials.indices, id: \.self) { index in
                    day(initials[index])
                        .frame(maxWidth: .infinity)
                }
            }
        } else if let first = hrv.points.first, let last = hrv.points.last {
            HStack {
                day(RecoveryText.day(first.date, withWeekday: false))
                Spacer()
                day(RecoveryText.day(last.date, withWeekday: false))
            }
        }
    }

    private func day(_ text: String) -> some View {
        Text(text)
            .font(.app(.caption2, .heavy))
            .foregroundStyle(Theme.muted)
    }
}
