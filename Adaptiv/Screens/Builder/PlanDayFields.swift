import AdaptivKit
import SwiftUI

/// A line of a form: its name, and the control on the right.
struct FormLine<Control: View>: View {
    let label: String
    @ViewBuilder let control: Control

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                name
                Spacer(minLength: 0)
                control
            }
            VStack(alignment: .leading, spacing: 4) {
                name
                control
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }

    private var name: some View {
        Text(label).font(.dm(16, .medium)).foregroundStyle(Theme.foreground)
    }
}

/// When a workout is planned: day or days, time and goal.
struct PlanDayFields: View {
    @Binding var details: PlanDetails
    /// The days when planning on several; nil is the one date of the details.
    @Binding var days: [CalendarDate]?
    @Binding var dayError: String?
    /// A new workout can be planned on several days.
    let allowsSeveralDays: Bool
    let today: CalendarDate
    let weekStart: WeekStart
    let goals: [IDName]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            day
            time
            if !goals.isEmpty { goalLine }
        }
    }

    @ViewBuilder private var day: some View {
        if allowsSeveralDays, let selected = days {
            FormLine(label: DaySelection.countLabel(selected.count)) {
                link("One day", identifier: AccessibilityID.builderSingleDay) {
                    dayError = nil
                    days = nil
                }
            }
            DayPickerView(today: today, weekStart: weekStart, openAt: details.date, selected: selected, toggle: toggle)
                .padding(.bottom, 12)
            if let dayError {
                Text(dayError).font(.dm(14)).foregroundStyle(Theme.danger).padding(.bottom, 12)
            }
        } else {
            FormLine(label: "Day") {
                HStack(spacing: 12) {
                    if allowsSeveralDays {
                        link("Several days", identifier: AccessibilityID.builderDays) { days = [details.date] }
                    }
                    DatePicker("Day", selection: date, displayedComponents: .date)
                        .labelsHidden()
                        .pickerCalendar()
                }
            }
        }
    }

    private var time: some View {
        FormLine(label: "Time") {
            HStack(spacing: 12) {
                if details.time.isEmpty {
                    link("Set a time", identifier: AccessibilityID.builderTime) { details.time = "12:00" }
                } else {
                    link("No time", identifier: AccessibilityID.builderTime) { details.time = "" }
                    DatePicker("Time", selection: clock, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .pickerCalendar()
                }
            }
        }
    }

    private var goalLine: some View {
        FormLine(label: "Goal") {
            Menu {
                Picker("Goal", selection: goal) {
                    Text("None").tag(UUID?.none)
                    ForEach(goals) { Text($0.name).tag(UUID?.some($0.id)) }
                }
            } label: {
                BlueChoice(text: goals.first { $0.id == details.goalId }?.name ?? "None", size: 16)
            }
        }
    }

    private var goal: Binding<UUID?> {
        Binding(get: { details.goalId }, set: { details.setGoal($0) })
    }

    private var date: Binding<Date> {
        Binding(
            get: { PickerValues.date(details.date) },
            set: { if let day = PickerValues.calendarDate($0) { details.date = day } })
    }

    private var clock: Binding<Date> {
        Binding(
            get: { PickerValues.time(details.time) },
            set: { details.time = PickerValues.timeText($0) })
    }

    private func toggle(_ date: CalendarDate) {
        let result = DaySelection.toggle(date, in: days ?? [])
        dayError = result.error
        days = result.selected
        if let first = result.selected.first { details.date = first }
    }

    private func link(_ text: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(text) {
            Keyboard.hide()
            action()
        }
        .font(.dm(15, .semibold))
        .foregroundStyle(Theme.structureText)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// Blue words with a small arrow: a tap opens the choices.
struct BlueChoice: View {
    let text: String
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: 3) {
            Text(text).font(.dm(size, .medium)).lineLimit(1)
            Icon.chevronDown.view(size - 1)
        }
        .foregroundStyle(Theme.structureText)
        .frame(minHeight: 32)
        .contentShape(Rectangle())
    }
}
