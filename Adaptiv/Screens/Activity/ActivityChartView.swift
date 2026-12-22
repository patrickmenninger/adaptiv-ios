import AdaptivKit
import Charts
import SwiftUI
import UIKit

/// One recorded series over time. A tap or a sideways drag reads a moment; a vertical drag scrolls.
struct ActivityChartView: View {
    let chart: ActivityChartData
    @State private var selected: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(chart.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            if let note = chart.note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            // Always there, so that the plot does not move when a moment is picked.
            Text(selected.flatMap { chart.tip(at: $0) } ?? " ")
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            plot
                .frame(height: 140)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(chart.summary)
                .accessibilityAddTraits(.isImage)
        }
    }

    /// Swift Charts has no reversed axis with a fixed domain, so an inverted chart plots negatives.
    private var sign: Double { chart.isInverted ? -1 : 1 }

    private var yDomain: ClosedRange<Double> {
        let domain = chart.series.domain
        return chart.isInverted ? -domain.upperBound...(-domain.lowerBound) : domain
    }

    private var xDomain: ClosedRange<Double> {
        let first = chart.t.first ?? 0
        return first...max(chart.t.last ?? first, first + 1)
    }

    private var plot: some View {
        let top = chart.topLabel
        let bottom = chart.bottomLabel
        let ticks = chart.series.ticks
        return Chart {
            ForEach(chart.series.segments.indices, id: \.self) { part in
                line(chart.series.segments[part], part: part)
            }
            selectionMarks
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: ticks.map(\.t)) { value in
                AxisValueLabel(anchor: .top) {
                    if let t = value.as(Double.self), let tick = ticks.first(where: { $0.t == t }) {
                        Text(tick.label)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .chartPlotStyle { area in
            area
                .overlay(alignment: .topLeading) {
                    Text(top)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                .overlay(alignment: .bottomLeading) {
                    if let bottom {
                        Text(bottom)
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        // A second tap on the moment shown hides it.
                        let index = sampleIndex(at: location, proxy: proxy, geometry: geometry)
                        selected = index == selected ? nil : index
                    }
                    .gesture(
                        SidewaysDrag { location in
                            selected = sampleIndex(at: location, proxy: proxy, geometry: geometry)
                        })
            }
        }
    }

    @ChartContentBuilder private func line(_ segment: [ActivityChart.Point], part: Int) -> some ChartContent {
        // A lone point draws no line.
        if segment.count == 1 {
            PointMark(x: .value("Time", segment[0].t), y: .value(chart.title, sign * segment[0].value))
                .symbolSize(12)
                .foregroundStyle(Theme.structureText)
        } else {
            ForEach(segment.indices, id: \.self) { index in
                LineMark(
                    x: .value("Time", segment[index].t),
                    y: .value(chart.title, sign * segment[index].value),
                    series: .value("Part", part)
                )
                .lineStyle(StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                .foregroundStyle(Theme.structureText)
            }
        }
    }

    @ChartContentBuilder private var selectionMarks: some ChartContent {
        if let selected, selected < chart.t.count, selected < chart.values.count {
            RuleMark(x: .value("Time", chart.t[selected]))
                .foregroundStyle(Theme.muted2)
            if let value = chart.values[selected] {
                PointMark(x: .value("Time", chart.t[selected]), y: .value(chart.title, sign * value))
                    .symbolSize(40)
                    .foregroundStyle(Theme.structureText)
            }
        }
    }

    private func sampleIndex(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Int? {
        guard let anchor = proxy.plotFrame else { return nil }
        let frame = geometry[anchor]
        let x = min(max(location.x - frame.minX, 0), frame.width)
        guard let moment = proxy.value(atX: x, as: Double.self) else { return nil }
        return chart.nearestIndex(t: moment)
    }
}

/// A drag that starts sideways. SwiftUI's own drag gesture would stop the page from scrolling.
private struct SidewaysDrag: UIGestureRecognizerRepresentable {
    let moved: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> SidewaysPanRecognizer {
        let recognizer = SidewaysPanRecognizer(target: nil, action: nil)
        recognizer.delegate = recognizer
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: SidewaysPanRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation)
        default: break
        }
    }
}

private final class SidewaysPanRecognizer: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let speed = velocity(in: view)
        return abs(speed.x) > abs(speed.y)
    }

    /// The page's swipe back waits until this drag has failed, which a vertical one does at once.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        other is UIPanGestureRecognizer && !(other.view is UIScrollView)
    }
}
