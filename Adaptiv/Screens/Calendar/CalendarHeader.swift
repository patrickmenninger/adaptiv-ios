import AdaptivKit
import SwiftUI

/// The range (a tap goes to today), the arrows, "+", the week/month switch and the week's totals.
struct CalendarHeader: View {
    let summary: CalendarHeaderSummary
    let mode: CalendarViewMode
    let today: CalendarDate?

    @Environment(AppNavigator.self) var navigator
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let top =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            top {
                title
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    arrow(
                        "chevron.backward", label: "Previous \(mode.rawValue)", to: summary.previous,
                        id: AccessibilityID.calendarPrevious)
                    arrow(
                        "chevron.forward", label: "Next \(mode.rawValue)", to: summary.next,
                        id: AccessibilityID.calendarNext)
                    addButton
                }
            }
            let bottom =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            bottom {
                picker
                if mode == .month {
                    EffortLegend()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else if let totals = summary.totals {
                    Text(totals)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.muted2)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var title: some View {
        Button {
            show(today)
        } label: {
            Text(summary.title ?? " ")
                .font(.headline.weight(.heavy))
                .foregroundStyle(Theme.foreground)
                .multilineTextAlignment(.leading)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary.title ?? "Calendar")
        .accessibilityHint("Goes to today")
        .accessibilityIdentifier(AccessibilityID.calendarRange)
    }

    private func show(_ date: CalendarDate?) {
        navigator.calendar = CalendarSelection(mode: mode, date: date)
    }

    private func arrow(_ symbol: String, label: String, to date: CalendarDate?, id: String) -> some View {
        Button {
            show(date)
        } label: {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.foreground)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(date == nil)
        .opacity(date == nil ? 0.4 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private var addButton: some View {
        Button {
            navigator.open(.newWorkout(summary.date ?? today))
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.bold))
                .foregroundStyle(Theme.onPrimary)
                .frame(width: 44, height: 44)
                .background(Theme.primary, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New workout")
        .accessibilityIdentifier(AccessibilityID.calendarAdd)
    }

    private var picker: some View {
        Picker(
            "View",
            selection: Binding(
                get: { mode },
                set: { navigator.calendar = CalendarSelection(mode: $0, date: summary.date) })
        ) {
            Text("Week").tag(CalendarViewMode.week)
            Text("Month").tag(CalendarViewMode.month)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 170)
    }
}

/// "Light ▪▪▪▪ Hard": the effort shades of the month grid.
struct EffortLegend: View {
    @ScaledMetric(relativeTo: .caption2) private var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 4) {
            Text("Light")
            ForEach(EffortLevel.allCases, id: \.self) { level in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.accent.opacity(level.shade))
                    .frame(width: size, height: size)
            }
            Text("Hard")
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(Theme.muted2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Effort scale, light to hard")
    }
}
