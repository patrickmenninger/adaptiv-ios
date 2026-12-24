import AdaptivKit
import SwiftUI

/// The page of one answer.
struct RecoveryContent: View {
    let page: RecoveryPage
    let load: RemoteViewModel<RecoveryGarminViewData>?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let sleep = page.sleep {
                RecoverySleepSection(sleep: sleep)
            } else {
                note(RecoveryPage.noSleep)
            }
            RowDivider()
            RecoveryHRVSection(hrv: page.hrv)
            RowDivider()
            RecoveryTiles(tiles: page.tiles)
            readiness
            note(RecoveryPage.patterns)
            RecoveryTodaySection(rows: page.today)
            trends
            unavailable
            note(RecoveryPage.closing)
        }
    }

    private var readiness: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Text("Training readiness")
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text("Not provided by Garmin")
                    .fontWeight(.heavy)
                    .foregroundStyle(Theme.foreground)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Training readiness")
                    .foregroundStyle(Theme.muted)
                Text("Not provided by Garmin")
                    .fontWeight(.heavy)
                    .foregroundStyle(Theme.foreground)
            }
        }
        .font(.app(.footnote))
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    private var trends: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading(title: "Trends") { EmptyView() }
            note(page.trendsNote)
            note(RecoveryPage.comparisonNote)
            VStack(alignment: .leading, spacing: 24) {
                RecoveryLoadSection(model: load)
                ForEach(page.trends) { trend in
                    RecoveryTrendChart(trend: trend)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.top, 8)
        }
    }

    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: RecoveryPage.unavailableTitle) { EmptyView() }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(RecoveryPage.unavailable, id: \.self) { name in
                    Text("• \(name)")
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.app(.footnote))
            .foregroundStyle(Theme.muted)
    }
}

/// A small capitals label with a colour dot.
private struct MetricLabel: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(text.uppercased())
                .font(.app(.caption, .bold))
                .foregroundStyle(Theme.muted2)
        }
    }
}

struct RecoverySleepSection: View {
    let sleep: RecoverySleepBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading
            duration
            if sleep.stages.isEmpty {
                small(RecoverySleepBlock.noStages)
            } else {
                stageBar
            }
            clockLine
            if !sleep.stages.isEmpty {
                small(RecoverySleepBlock.noTimeline)
            }
            if sleep.bed == nil || sleep.wake == nil {
                small(RecoverySleepBlock.noTimes)
            }
            if let naps = sleep.naps {
                small(naps)
            }
        }
    }

    private var heading: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                MetricLabel(text: "Sleep", color: Theme.stLight)
                Spacer()
                score
            }
            VStack(alignment: .leading, spacing: 2) {
                MetricLabel(text: "Sleep", color: Theme.stLight)
                score
            }
        }
    }

    private var score: some View {
        Text(sleep.scoreText)
            .font(.app(.caption, .bold))
            .foregroundStyle(Theme.muted)
            .accessibilityLabel(sleep.scoreSpoken)
    }

    private var duration: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(sleep.duration)
                .font(.app(.largeTitle, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            if let change = sleep.change {
                Text(change.note)
                    .font(.app(.caption, .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityLabel(change.spoken)
            }
        }
    }

    private var stageBar: some View {
        let total = sleep.stages.reduce(0) { $0 + $1.seconds }
        let gaps = CGFloat(sleep.stages.count - 1) * 2
        return GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(sleep.stages, id: \.kind) { stage in
                    Rectangle()
                        .fill(color(stage.kind))
                        .frame(width: max(0, geometry.size.width - gaps) * (stage.seconds / total))
                }
            }
        }
        .frame(height: 14)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sleep.stagesLabel)
        .accessibilityAddTraits(.isImage)
    }

    private var clockLine: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) {
                small(sleep.bed ?? "—")
                Spacer()
                small(sleep.stagesSummary)
                Spacer()
                small(sleep.wake ?? "—")
            }
            VStack(alignment: .leading, spacing: 2) {
                small("Bed \(sleep.bed ?? "—")")
                small("Wake \(sleep.wake ?? "—")")
                small(sleep.stagesSummary)
            }
        }
    }

    private func color(_ kind: RecoverySleepBlock.Stage.Kind) -> Color {
        switch kind {
        case .deep: Theme.stDeep
        case .light: Theme.stLight
        case .rem: Theme.stRem
        case .awake: Theme.stAwake
        }
    }

    private func small(_ text: String) -> some View {
        Text(text)
            .font(.app(.caption, .medium).monospacedDigit())
            .foregroundStyle(Theme.muted)
    }
}

struct RecoveryHRVSection: View {
    let hrv: RecoveryHRVBlock

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading
            value
            if let stale = hrv.staleText {
                Text(stale)
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
            }
            if hrv.bars.isEmpty {
                Text(RecoveryHRVBlock.emptyText)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            } else {
                RecoveryHRVChart(hrv: hrv)
            }
        }
    }

    private var heading: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                MetricLabel(text: "HRV overnight", color: Theme.mHrv)
                Spacer()
                baseline
            }
            VStack(alignment: .leading, spacing: 2) {
                MetricLabel(text: "HRV overnight", color: Theme.mHrv)
                baseline
            }
        }
    }

    @ViewBuilder private var baseline: some View {
        if let text = hrv.baselineText {
            Text(text)
                .font(.app(.caption, .bold))
                .foregroundStyle(Theme.muted)
        }
    }

    private var value: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(hrv.value)
                .font(.app(.title, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            if let unit = hrv.unit {
                Text(unit)
                    .font(.app(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct RecoveryTiles: View {
    let tiles: [RecoveryTile]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            ForEach(tiles) { tile in
                VStack(alignment: .leading, spacing: 2) {
                    MetricLabel(text: tile.label, color: color(tile.kind))
                    Text(tile.value ?? "—")
                        .font(.app(.title2, .heavy).monospacedDigit())
                        .foregroundStyle(Theme.foreground)
                    Text(tile.detail)
                        .font(.app(.caption2, .semibold))
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tile.accessibilityLabel)
            }
        }
    }

    private func color(_ kind: RecoveryTile.Kind) -> Color {
        switch kind {
        case .restingHeartRate: Theme.mRhr
        case .bodyBattery: Theme.mBattery
        case .stress: Theme.cSwim
        }
    }
}

struct RecoveryTodaySection: View {
    let rows: [RecoveryTodayRow]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "Recovery today") { EmptyView() }
            VStack(alignment: .leading, spacing: 0) {
                Text(RecoveryPage.todayNote)
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 4)
                ForEach(rows) { row in
                    if row.id != rows.first?.id { RowDivider() }
                    line(row)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func line(_ row: RecoveryTodayRow) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            Text(row.label)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
                Text(row.value ?? "—")
                    .foregroundStyle(Theme.foreground)
                if let change = row.change {
                    Text(change.note)
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                }
                if let date = row.date {
                    Text(date)
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .font(.app(.subheadline))
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }
}
