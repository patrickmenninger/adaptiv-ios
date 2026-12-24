import AdaptivKit
import SwiftUI

/// The page of one answer.
struct RecoveryContent: View {
    let page: RecoveryPage
    let load: RemoteViewModel<RecoveryGarminViewData>?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let sleep = page.sleep {
                RecoverySleepSection(sleep: sleep)
            } else {
                note(RecoveryPage.noSleep)
            }
            Hairline()
            RecoveryHRVSection(hrv: page.hrv)
            Hairline()
            RecoveryTiles(tiles: page.tiles)
            Hairline()
            readiness
            note(RecoveryPage.patterns)
            RecoveryTodaySection(rows: page.today)
            trends
            unavailable
            note(RecoveryPage.closing)
        }
        .padding(.top, 12)
    }

    private var readiness: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Text("Training readiness").foregroundStyle(Theme.muted)
                Spacer()
                Text("Not provided by Garmin").fontWeight(.semibold).foregroundStyle(Theme.foreground)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Training readiness").foregroundStyle(Theme.muted)
                Text("Not provided by Garmin").fontWeight(.semibold).foregroundStyle(Theme.foreground)
            }
        }
        .font(.dm(15))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var trends: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: "Trends")
            note(page.trendsNote)
            note(RecoveryPage.comparisonNote)
            VStack(alignment: .leading, spacing: 28) {
                RecoveryLoadSection(model: load)
                ForEach(page.trends) { trend in
                    RecoveryTrendChart(trend: trend)
                }
            }
            .padding(.top, 14)
        }
    }

    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: RecoveryPage.unavailableTitle)
            ForEach(RecoveryPage.unavailable, id: \.self) { name in
                Text(name)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .overlay(alignment: .bottom) { Hairline() }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
    }
}

/// A metric's name beside a dot of its colour.
private struct MetricLabel: View {
    let text: String
    let color: Color
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(text)
                .font(.dm(size, .bold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

struct RecoverySleepSection: View {
    let sleep: RecoverySleepBlock
    @State private var selected: Int?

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
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
            .accessibilityLabel(sleep.scoreSpoken)
    }

    private var duration: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(sleep.duration)
                .font(.dm(38, .light).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            if let change = sleep.change {
                Text(change.note)
                    .font(.dm(14))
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
                ForEach(Array(sleep.stages.enumerated()), id: \.element.kind) { index, stage in
                    Rectangle()
                        .fill(color(stage.kind))
                        .opacity(selected == nil || selected == index ? 1 : 0.4)
                        .frame(width: max(0, geometry.size.width - gaps) * (stage.seconds / total))
                }
            }
        }
        .frame(height: 14)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        // Room for a finger around a thin bar.
        .padding(.vertical, 8)
        .holdToRead($selected) { point, size in
            var end = 0.0
            for (index, stage) in sleep.stages.enumerated() {
                end += stage.seconds / total
                if point.x <= size.width * end { return index }
            }
            return sleep.stages.indices.last
        }
        .overlay(alignment: .top) { ReadingTip(text: reading).fixedSize().offset(y: -32) }
        .padding(.vertical, -8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sleep.stagesLabel)
        .accessibilityAddTraits(.isImage)
    }

    private var reading: String? {
        guard let selected, sleep.stages.indices.contains(selected) else { return nil }
        return "\(sleep.stages[selected].label) \(RecoveryText.hoursMinutes(sleep.stages[selected].seconds))"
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
            .font(.dm(14).monospacedDigit())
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
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
            if hrv.bars.isEmpty {
                Text(RecoveryHRVBlock.emptyText)
                    .font(.dm(14))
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
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
    }

    private var value: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(hrv.value)
                .font(.dm(38, .light).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            if let unit = hrv.unit {
                Text(unit)
                    .font(.dm(16))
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
                    Text(tile.value ?? "—")
                        .font(.dm(28, .light).monospacedDigit())
                        .foregroundStyle(Theme.foreground)
                    MetricLabel(text: tile.label, color: color(tile.kind), size: 14)
                    Text(tile.detail)
                        .font(.dm(13))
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
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Recovery today")
            Text(RecoveryPage.todayNote)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
                .padding(.top, 4)
                .padding(.bottom, 4)
            ForEach(rows) { row in
                line(row)
                    .overlay(alignment: .bottom) { Hairline() }
            }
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
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
                Text(row.value ?? "—")
                    .font(.dm(16, .semibold))
                    .foregroundStyle(Theme.foreground)
                if let change = row.change {
                    Text(change.note)
                        .font(.dm(13))
                        .foregroundStyle(Theme.muted)
                }
                if let date = row.date {
                    Text(date)
                        .font(.dm(13))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .font(.dm(16))
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
    }
}
