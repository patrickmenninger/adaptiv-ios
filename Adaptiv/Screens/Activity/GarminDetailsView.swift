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
        VStack(alignment: .leading, spacing: 20) {
            route
            if !content.metrics.isEmpty {
                tiles(content.metrics)
            }
            afterMetrics()
            if !content.scores.isEmpty {
                section("Garmin scores") { tiles(content.scores) }
            }
            if !content.zones.isEmpty {
                section("Garmin HR zones") { zones }
            }
            if !content.strengthSets.isEmpty {
                section("Strength sets (Garmin)") { strengthSets }
            }
            charts
            if !content.laps.isEmpty {
                section("Garmin laps") { laps }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var route: some View {
        if let route = content.route {
            RouteMapView(route: route)
        } else {
            muted("No GPS track for this activity")
        }
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: title) { EmptyView() }
            rows()
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
    }

    // Not a lazy grid: its rows would be missing for VoiceOver until they are scrolled near.
    private func tiles(_ metrics: [GarminDetailContent.Metric]) -> some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        return Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Array(stride(from: 0, to: metrics.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(metrics[start..<min(start + columns, metrics.count)]) { metric in
                        tile(metric)
                    }
                }
            }
        }
    }

    private func tile(_ metric: GarminDetailContent.Metric) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(metric.label)
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
            Text(metric.value)
                .font(.app(.title3, .semibold))
                .foregroundStyle(Theme.foreground)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.soft2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(metric.label): \(metric.value)")
    }

    private var zones: some View {
        // Every row gives its texts the same width, so that the bars can be compared.
        let widest = content.zones.map(\.time).max { $0.count < $1.count } ?? ""
        return VStack(spacing: 10) {
            ForEach(content.zones) { zone in
                HStack(spacing: 8) {
                    Text("Zone \(zone.id)")
                    ProgressBar(fraction: zone.fraction, color: Theme.structureText)
                        .accessibilityHidden(true)
                    Text(widest)
                        .hidden()
                        .overlay(alignment: .trailing) {
                            Text(zone.time)
                                .fixedSize()
                        }
                }
                .font(.app(.subheadline).monospacedDigit())
                .foregroundStyle(Theme.foreground)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Zone \(zone.id): \(zone.time == "—" ? "no data" : zone.time)")
            }
        }
        .padding(16)
        .card()
    }

    private var strengthSets: some View {
        VStack(spacing: 0) {
            ForEach(content.strengthSets) { entry in
                if entry.id != content.strengthSets.first?.id { RowDivider() }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        setName(entry)
                        Spacer()
                        muted(entry.detail)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        setName(entry)
                        muted(entry.detail)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16)
        .card()
    }

    private func setName(_ entry: GarminDetailContent.StrengthSet) -> some View {
        Text(entry.name)
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.foreground)
    }

    @ViewBuilder private var charts: some View {
        if !content.hasSamples {
            section("Charts") {
                muted(
                    "No time-series data yet. It appears after the next Garmin sync imports this activity's file.")
            }
        } else if !content.charts.isEmpty {
            section("Charts") {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(content.charts) { chart in
                        ActivityChartView(chart: chart)
                    }
                }
                .padding(16)
                .card()
            }
        }
    }

    private var laps: some View {
        VStack(spacing: 0) {
            ForEach(content.laps) { lap in
                if lap.id != content.laps.first?.id { RowDivider() }
                lapRow(lap)
            }
        }
        .padding(.horizontal, 16)
        .card()
    }

    private func lapRow(_ lap: GarminDetailContent.Lap) -> some View {
        let first = "\(lap.title) · \(lap.distance) · \(lap.time)"
        var second = "\(content.lapSpeedLabel) \(lap.speed) · Avg HR \(lap.heartRate)"
        if let power = lap.power { second += " · Power \(power)" }
        return VStack(alignment: .leading, spacing: 2) {
            Text(first)
                .font(.app(.subheadline, .medium))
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
