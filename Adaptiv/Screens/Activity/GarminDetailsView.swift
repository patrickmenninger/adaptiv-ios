import AdaptivKit
import SwiftUI

/// The route, Garmin's stats, scores, HR zones, strength sets, charts and laps of one activity, with a
/// slot under the stats: the web app's `GarminDetails`.
struct GarminDetailsView<AfterMetrics: View>: View {
    let content: GarminDetailContent
    @ViewBuilder let afterMetrics: () -> AfterMetrics
    // Not private, or the memberwise initializer would be.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !content.top.isEmpty { ValueRow(values: content.top, size: 26).padding(.top, 18) }
            route
            afterMetrics()
            charts
            if !content.zones.isEmpty {
                section("Time in heart rate zones") { zones }
            }
            if !content.effect.isEmpty {
                section("Effect on your body") { rows(content.effect) }
            }
            if !content.more.isEmpty {
                section("More") { rows(content.more) }
            }
            if !content.strengthSets.isEmpty {
                section("Sets your watch counted") {
                    rows(content.strengthSets.map { GarminDetailContent.Metric(label: $0.name, value: $0.detail) })
                }
            }
            if !content.laps.isEmpty {
                section("Laps") { laps }
            }
            Text("Recorded by your Garmin watch").font(.dm(14)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var route: some View {
        if let route = content.route {
            RouteMapView(route: route)
        }
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: title)
            rows()
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text).font(.dm(14)).foregroundStyle(Theme.muted)
    }

    private func rows(_ metrics: [GarminDetailContent.Metric]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                FinishedFieldRow(field: FinishedWorkout.Field(label: metric.label, value: metric.value))
            }
        }
    }

    private var zones: some View {
        AmountBars(
            bars: content.zones.map {
                AmountBar(id: "\($0.id)", name: "Zone \($0.id)", value: $0.time, part: $0.fraction)
            }, color: Theme.structureText)
    }

    @ViewBuilder private var charts: some View {
        if !content.hasSamples {
            muted("The graphs come with the next Garmin sync.")
        } else if !content.charts.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(content.charts) { ActivityChartView(chart: $0) }
            }
        }
    }

    private var laps: some View {
        VStack(spacing: 0) {
            ForEach(content.laps) { lap in
                lapRow(lap).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }

    private func lapRow(_ lap: GarminDetailContent.Lap) -> some View {
        let first = "\(lap.title) · \(lap.distance) · \(lap.time)"
        var second = "\(content.lapSpeedLabel) \(lap.speed) · Avg HR \(lap.heartRate)"
        if let power = lap.power { second += " · Power \(power)" }
        return VStack(alignment: .leading, spacing: 2) {
            Text(first)
                .font(.dm(16, .medium))
                .foregroundStyle(Theme.foreground)
            muted(second)
        }
        .monospacedDigit()
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(first), \(second)".replacingOccurrences(of: " · ", with: ", "))
    }
}
