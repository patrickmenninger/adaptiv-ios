import AdaptivKit
import SwiftUI

/// A workout as Home and the calendar's day show it: time, sport, name and detail, and on the right how long
/// and how it stands. At accessibility text sizes the parts stack.
struct WorkoutRow: View {
    let row: TodayRowSummary
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var timeWidth: CGFloat = 46

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        icon
                        time
                    }
                    name
                    status(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    time.frame(width: timeWidth, alignment: .leading)
                    icon
                    name.frame(maxWidth: .infinity, alignment: .leading)
                    status(.trailing)
                    Icon.chevronRight.view(18).foregroundStyle(Theme.structureText).padding(.leading, -4)
                }
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 74)
        .contentShape(Rectangle())
    }

    private var icon: some View {
        WorkoutStyle.icon(row.type).view(26).foregroundStyle(WorkoutStyle.color(row.type))
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.time?.time ?? "—").font(.dm(18, .bold))
                .foregroundStyle(row.time == nil ? Theme.muted : Theme.foreground)
            if let period = row.time?.period {
                Text(period).font(.dm(13, .semibold)).foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(1)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.title).font(.dm(17, .bold)).foregroundStyle(Theme.foreground)
            if let detail = row.detail {
                Text(detail).font(.dm(14)).foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
    }

    private func status(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            if let startedAt = row.startedAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(HomeText.elapsed(HomeText.elapsedSeconds(since: startedAt, now: context.date)))
                        .foregroundStyle(Theme.structureText)
                }
            } else if let planned = row.planned {
                Text(planned)
            }
            HStack(spacing: 5) {
                if let severity = row.noteSeverity {
                    Circle().fill(WorkoutStyle.noteColor(severity)).frame(width: 7, height: 7)
                }
                Text(row.status == "Completed" ? "Done" : row.status)
            }
        }
        .font(.dm(14, .medium))
        .foregroundStyle(Theme.muted)
        .lineLimit(1)
    }
}
