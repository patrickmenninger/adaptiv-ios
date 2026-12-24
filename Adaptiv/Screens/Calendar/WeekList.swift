import AdaptivKit
import SwiftUI

/// The seven days of a week: today open in a blue panel, what is over faded. A plain stack, so that every day
/// exists for VoiceOver.
struct WeekList: View {
    let week: CalendarWeekSummary
    let unit: DistanceUnit
    /// A workout is running, so none can be started.
    let isBusy: Bool
    let openDay: (CalendarDate) -> Void
    let openReview: (GarminReviewViewData.Item) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(week.days) { day in
                if day.isToday {
                    TodayPanel(day: day, isBusy: isBusy, openDay: { openDay(day.date) })
                } else {
                    WeekDay(day: day, openDay: { openDay(day.date) })
                }
                ForEach(day.entries?.review ?? []) { item in
                    CalendarReviewLine(item: item, unit: unit) { openReview(item) }
                        .padding(.leading, 100)
                        .padding(.trailing, 22)
                }
            }
        }
    }
}

/// One line for each workout; the date stands at the first.
private struct WeekDay: View {
    let day: CalendarWeekDay
    let openDay: () -> Void
    @ScaledMetric private var dateWidth: CGFloat = 78

    var body: some View {
        VStack(spacing: 0) {
            if let entries = day.entries {
                if entries.rows.isEmpty {
                    line(isFirst: true) {
                        Text(entries.hasUnsupported ? "Needs a newer version of the app" : "Rest")
                            .font(.dm(17, .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onTapGesture(perform: openDay)
                }
                ForEach(entries.rows) { row in
                    line(isFirst: row.id == entries.rows.first?.id) {
                        NavigationLink(value: AppRoute(row.target)) { WeekRow(row: row) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(row.accessibilityLabel)
                            .accessibilityIdentifier(AccessibilityID.calendarEntry(row.id))
                    }
                }
            } else {
                // Not loaded: a blank, never "Rest".
                line(isFirst: true) {
                    RoundedRectangle(cornerRadius: 8).fill(Theme.cell).frame(height: 28)
                        .accessibilityElement()
                        .accessibilityLabel("\(day.accessibilityLabel), not loaded")
                }
            }
        }
        .padding(.horizontal, 22)
    }

    private func line<Content: View>(isFirst: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 0) {
            Group {
                if isFirst {
                    Button(action: openDay) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(day.date.day)").font(.dm(22)).foregroundStyle(isOver ? Theme.muted : Theme.foreground)
                            Text(day.weekday.capitalized).font(.dm(14, .medium)).foregroundStyle(Theme.muted)
                        }
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.accessibilityLabel)
                    .accessibilityIdentifier(AccessibilityID.calendarDay(day.date.description))
                } else {
                    Color.clear
                }
            }
            .frame(width: dateWidth, alignment: .leading)
            content()
        }
        .frame(minHeight: isFirst ? 58 : 46)
        .contentShape(Rectangle())
    }

    /// Everything on it is done or was missed.
    private var isOver: Bool {
        guard let rows = day.entries?.rows, !rows.isEmpty else { return false }
        return rows.allSatisfy { $0.mark == .done || $0.mark == .skipped }
    }
}

private struct WeekRow: View {
    let row: CalendarRow

    var body: some View {
        let isOver = row.mark == .done || row.mark == .skipped
        HStack(spacing: 10) {
            CalendarRowIcon(type: row.type).foregroundStyle(row.type.map(WorkoutStyle.color) ?? Theme.structureText)
            Text(row.title)
                .font(.dm(17, isOver ? .medium : .bold))
                .foregroundStyle(isOver ? Theme.muted : Theme.foreground)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.trailing).font(.dm(14, .medium)).foregroundStyle(Theme.muted)
            Group {
                switch row.mark {
                case .done: Icon.check.view(16)
                case .skipped: Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.6])).frame(width: 15, height: 15)
                default: Color.clear
                }
            }
            .foregroundStyle(Theme.muted)
            .frame(width: 16, height: 16)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
    }
}

struct CalendarRowIcon: View {
    /// Nil for a goal's date.
    let type: String?

    var body: some View {
        (type.map(WorkoutStyle.icon) ?? .target).view(22)
    }
}

/// Today, open: what is done, and what comes next with the way to start it.
private struct TodayPanel: View {
    let day: CalendarWeekDay
    let isBusy: Bool
    let openDay: () -> Void
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        let rows = day.entries?.rows ?? []
        let next = rows.first { $0.mark == .ahead }
        VStack(alignment: .leading, spacing: 16) {
            Button(action: openDay) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(day.date.day)").font(.dm(46, .light)).kerning(-1.4)
                    Text(CalendarText.weekday(day.date)).font(.dm(17, .semibold))
                    Spacer()
                    Text("Today").font(.dm(14, .medium)).foregroundStyle(Theme.skyText)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.calendarDay(day.date.description))
            if rows.isEmpty {
                Text(day.entries == nil ? " " : "Rest day").font(.dm(17, .medium)).foregroundStyle(Theme.skyText)
            }
            ForEach(rows) { row in
                HStack(spacing: 10) {
                    Button {
                        navigator.open(AppRoute(row.target))
                    } label: {
                        label(row, isNext: row.id == next?.id)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(row.accessibilityLabel)
                    .accessibilityIdentifier(AccessibilityID.calendarEntry(row.id))
                    if row.id == next?.id, !isBusy, case .workout = row.target {
                        Button("Start") { navigator.open(AppRoute(row.target)) }
                            .font(.dm(15, .bold))
                            .foregroundStyle(Color(red: 26 / 255, green: 95 / 255, blue: 184 / 255))
                            .padding(.horizontal, 20)
                            .frame(minHeight: 44)
                            .background(.white, in: Capsule())
                            .accessibilityLabel("Start \(row.title)")
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .padding(.leading, -6)
        .background { BluePanel(cornerRadius: 30) }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func label(_ row: CalendarRow, isNext: Bool) -> some View {
        HStack(spacing: 10) {
            CalendarRowIcon(type: row.type)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.dm(isNext ? 20 : 17, isNext ? .bold : .medium))
                    .foregroundStyle(isNext ? .white : Theme.skyText)
                if isNext { Text(row.meta).font(.dm(14)).foregroundStyle(Theme.skyText) }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isNext {
                Text(row.trailing).font(.dm(14, .medium)).foregroundStyle(Theme.skyText)
                if row.mark == .done { Icon.check.view(16) }
            }
        }
        .contentShape(Rectangle())
    }
}
