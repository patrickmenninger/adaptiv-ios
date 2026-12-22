import AdaptivKit
import SwiftUI

/// Time, sport, title and detail, with the duration or the live timer and the status on the right.
/// At accessibility text sizes the parts stack.
struct TodayRow: View {
    let row: TodayRowSummary
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var timeWidth: CGFloat = 52

    var body: some View {
        NavigationLink(value: row.sessionId.map(AppRoute.session) ?? AppRoute.workout(row.id)) {
            Group {
                if typeSize.isAccessibilitySize {
                    stacked
                } else {
                    columns
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.todayRow(row.id.uuidString.lowercased()))
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: 10) {
            time
                .frame(width: timeWidth, alignment: .leading)
            symbol
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    titleBlock
                        .frame(maxWidth: .infinity, alignment: .leading)
                    trailing(alignment: .trailing)
                }
                extras
            }
            chevron
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                symbol
                time
                Spacer()
                chevron
            }
            titleBlock
            trailing(alignment: .leading)
            extras
        }
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(row.time?.time ?? "—")
                .font(.headline.weight(.heavy).monospacedDigit())
                .foregroundStyle(row.time == nil ? Theme.muted2 : Theme.foreground)
            if let period = row.time?.period {
                Text(period)
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(Theme.muted2)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let severity = row.noteSeverity {
                Circle()
                    .fill(WorkoutStyle.noteColor(severity))
                    .frame(width: 10, height: 10)
                    .offset(x: 6, y: -2)
            }
        }
    }

    private var symbol: some View {
        Image(systemName: WorkoutStyle.symbol(row.type))
            .foregroundStyle(WorkoutStyle.color(row.type))
            .frame(minWidth: 26)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.structureText)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.title)
                .font(.headline)
                .foregroundStyle(Theme.foreground)
            if let detail = row.detail {
                Text(detail)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            }
            // Never cut short, so it has a line of its own.
            if row.isUnplanned {
                Text("Unplanned")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.muted)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func trailing(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            if let startedAt = row.startedAt {
                LiveElapsed(startedAt: startedAt)
            } else if let planned = row.planned {
                Text(planned)
                    .font(.footnote.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
            Text(row.status)
                .font(.caption.weight(.bold))
                .foregroundStyle(statusColor)
        }
    }

    private var statusColor: Color {
        switch row.tone {
        case .good: Theme.good
        case .accent: Theme.accentText
        case .muted: Theme.muted2
        }
    }

    @ViewBuilder private var extras: some View {
        if let progress = row.progress {
            HStack(spacing: 10) {
                ProgressBar(fraction: progress.fraction, color: Theme.cLift)
                Text(progress.text)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .fixedSize()
            }
        }
        if let strip = row.strip {
            StructureStrip(parts: strip, color: WorkoutStyle.color(row.type))
        }
    }
}

/// Time since the session started. The row's label says "in progress" instead.
private struct LiveElapsed: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text("● \(HomeText.elapsed(HomeText.elapsedSeconds(since: startedAt, now: context.date)))")
                .font(.footnote.weight(.heavy).monospacedDigit())
                .foregroundStyle(Theme.accentText)
        }
    }
}

struct ProgressBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        Capsule()
            .fill(Theme.cell)
            .frame(height: 5)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
    }
}

/// The planned steps of a cardio workout, as wide as they are long.
private struct StructureStrip: View {
    let parts: [TodayRowSummary.StripPart]
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 2
            let total = max(parts.reduce(0) { $0 + $1.seconds }, 1)
            let width = max(proxy.size.width - spacing * CGFloat(parts.count - 1), 0)
            HStack(spacing: spacing) {
                ForEach(parts.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color.opacity(parts[index].opacity))
                        .frame(width: width * CGFloat(parts[index].seconds / total))
                }
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}
