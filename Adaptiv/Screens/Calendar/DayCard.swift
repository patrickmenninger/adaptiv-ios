import AdaptivKit
import SwiftUI

/// A day in the popup: its workouts, what waits for review, the night before, and on today the way to start.
struct DayCard: View {
    let day: CalendarDaySummary
    let isToday: Bool
    let isRunning: Bool
    let unit: DistanceUnit
    let open: (AppRoute) -> Void
    let add: () -> Void
    let openReview: (GarminReviewViewData.Item) -> Void
    let start: () -> Void
    @Environment(\.closePopup) private var close

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(day.rows) { row in
                if row.id != day.rows.first?.id { Hairline() }
                Button {
                    close()
                    open(AppRoute(row.target))
                } label: {
                    DayCardRow(row: row)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.calendarEntry(row.id))
            }
            if day.hasUnsupported {
                Text("Something here needs a newer version of the app.").font(.dm(13)).foregroundStyle(Theme.muted)
            }
            ForEach(day.review) { item in
                CalendarReviewLine(item: item, unit: unit) {
                    close()
                    openReview(item)
                }
            }
            if let night = day.night {
                nightBefore(night).padding(.top, 14)
            }
            HStack {
                Button("Add a workout") {
                    close()
                    add()
                }
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityID.daySheetAdd)
                Spacer()
                if let chip = day.chip { Text(chip.text).font(.dm(13)).foregroundStyle(Theme.muted) }
            }
            .padding(.top, 6)
            if isToday {
                Button {
                    close()
                    start()
                } label: {
                    HStack(spacing: 8) {
                        Icon.play.view(15)
                        Text(isRunning ? "Resume" : "Start workout")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill(.large))
                .padding(.top, 8)
                .accessibilityIdentifier(AccessibilityID.startWorkout)
            }
        }
    }

    private func nightBefore(_ values: [CalendarDaySummary.Value]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Night before, from Garmin").font(.dm(13, .medium)).foregroundStyle(Theme.muted)
            HStack(alignment: .top) {
                ForEach(values) { value in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(value.value).font(.dm(18)).foregroundStyle(Theme.foreground)
                        Text(value.label).font(.dm(12)).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct DayCardRow: View {
    let row: CalendarRow
    @ScaledMetric private var timeWidth: CGFloat = 46

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.time?.time ?? "—").font(.dm(18, .bold))
                    .foregroundStyle(row.time == nil ? Theme.muted : Theme.foreground)
                if let period = row.time?.period {
                    Text(period).font(.dm(13, .semibold)).foregroundStyle(Theme.muted)
                }
            }
            .frame(width: timeWidth, alignment: .leading)
            CalendarRowIcon(type: row.type).foregroundStyle(row.type.map(WorkoutStyle.color) ?? Theme.structureText)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(.dm(17, .bold)).foregroundStyle(Theme.foreground)
                Text(row.detail ?? row.meta).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 3) {
                if let length = row.length { Text(length) }
                if let status = row.status {
                    HStack(spacing: 5) {
                        dot
                        Text(status.text)
                    }
                }
            }
            .font(.dm(14, .medium))
            .foregroundStyle(Theme.muted)
            Icon.chevronRight.view(18).foregroundStyle(Theme.structureText).padding(.leading, -4)
        }
        .frame(minHeight: 70)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var dot: some View {
        let color = row.type.map(WorkoutStyle.color) ?? Theme.muted
        Group {
            switch row.mark {
            case .done: Circle().fill(color)
            case .ahead: Circle().fill(color.opacity(0.18)).overlay(Circle().strokeBorder(color, lineWidth: 1.3))
            case .skipped: Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.3, dash: [2.4, 2]))
            case nil: Color.clear
            }
        }
        .frame(width: 11, height: 11)
    }
}
