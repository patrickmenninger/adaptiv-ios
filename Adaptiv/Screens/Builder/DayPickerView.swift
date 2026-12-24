import AdaptivKit
import SwiftUI

/// A month grid where any number of days can be ticked.
struct DayPickerView: View {
    let today: CalendarDate
    let weekStart: WeekStart
    let selected: [CalendarDate]
    let toggle: (CalendarDate) -> Void
    /// Days that get a dot: the workout is already planned there.
    let planned: Set<CalendarDate>

    @State private var month: CalendarDate

    init(
        today: CalendarDate, weekStart: WeekStart, openAt: CalendarDate, selected: [CalendarDate],
        planned: Set<CalendarDate> = [], toggle: @escaping (CalendarDate) -> Void
    ) {
        self.today = today
        self.weekStart = weekStart
        self.selected = selected
        self.toggle = toggle
        self.planned = planned
        _month = State(initialValue: DaySelection.monthStart(openAt))
    }

    var body: some View {
        let cells = DaySelection.cells(month, weekStart: weekStart)
        VStack(spacing: 8) {
            HStack {
                arrow("chevron.backward", label: "Previous month", by: -1)
                Text(CalendarText.monthTitle(month))
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity)
                arrow("chevron.forward", label: "Next month", by: 1)
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 4) {
                GridRow {
                    ForEach(CalendarMath.weekdayHeaders(weekStart: weekStart, style: .short), id: \.self) { name in
                        Text(name)
                            .font(.app(.caption2))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(Array(stride(from: 0, to: cells.count, by: 7)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<start + 7, id: \.self) { index in
                            if index < cells.count, let date = cells[index] {
                                day(date)
                            } else {
                                Color.clear
                                    .gridCellUnsizedAxes(.vertical)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                }
            }
            // Seven columns leave no room for the largest sizes.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    private func arrow(_ symbol: String, label: String, by months: Int) -> some View {
        Button {
            month = DaySelection.shiftMonth(month, months)
        } label: {
            Image(systemName: symbol)
                .font(.app(.body, .semibold))
                .foregroundStyle(Theme.foreground)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func day(_ date: CalendarDate) -> some View {
        let isSelected = selected.contains(date)
        let isToday = date == today
        return Button {
            toggle(date)
        } label: {
            Text("\(date.day)")
                .font(.app(.subheadline, isSelected ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isSelected ? Theme.onPrimary : Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if isSelected {
                        Circle().fill(Theme.primary)
                    } else if isToday {
                        Circle().strokeBorder(Theme.accent, lineWidth: 1)
                    }
                }
                .overlay(alignment: .bottom) {
                    if planned.contains(date) {
                        Circle()
                            .fill(isSelected ? Theme.onPrimary : Theme.structureText)
                            .frame(width: 5, height: 5)
                            .padding(.bottom, 5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DaySelection.dayLabel(date, today: isToday, planned: planned.contains(date)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.builderDay(date.description))
    }
}
