import AdaptivKit
import SwiftUI

/// Which days are shown, with the ways to the ones before and after, and how much of the time is done. A tap
/// on the dates goes to today.
struct CalendarRangeLine: View {
    let summary: CalendarHeaderSummary
    let mode: CalendarViewMode
    let today: CalendarDate?
    let view: CalendarViewData?
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        HStack(spacing: 0) {
            arrow(.chevronLeft, "Previous \(mode.rawValue)", to: summary.previous, AccessibilityID.calendarPrevious)
                .padding(.leading, -14)
            Button {
                show(nil)
            } label: {
                Text(title)
                    .font(.dm(15, .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Goes to today")
            .accessibilityIdentifier(AccessibilityID.calendarTitle)
            arrow(.chevronRight, "Next \(mode.rawValue)", to: summary.next, AccessibilityID.calendarNext)
            Spacer(minLength: 4)
            if let totals {
                Text(totals).font(.dm(15, .medium)).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 2)
    }

    private var title: String {
        if mode == .week, let date = summary.date, let view,
            let week = try? CalendarMath.weekRange(date, weekStart: view.weekStart)
        {
            return CalendarText.longWeekRange(week.start, week.end)
        }
        return summary.title ?? " "
    }

    private var totals: String? {
        guard let view, let date = summary.date else { return nil }
        switch mode {
        case .week:
            guard let week = try? CalendarMath.weekRange(date, weekStart: view.weekStart) else { return nil }
            return CalendarTotals.text(view, days: (0..<7).compactMap { try? CalendarMath.addDays(week.start, $0) })
        case .month:
            let days = (1...31).compactMap { CalendarDate(year: date.year, month: date.month, day: $0) }
            return CalendarTotals.text(view, days: days)
        }
    }

    private func arrow(_ icon: Icon, _ label: String, to date: CalendarDate?, _ identifier: String) -> some View {
        Button {
            show(date)
        } label: {
            icon.view(18).foregroundStyle(Theme.muted).frame(width: 36, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(date == nil)
        .opacity(date == nil ? 0.4 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func show(_ date: CalendarDate?) {
        navigator.calendar = CalendarSelection(mode: mode, date: date)
    }
}
