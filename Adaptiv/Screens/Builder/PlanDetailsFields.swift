import AdaptivKit
import SwiftUI

/// The fields around a workout's content that every builder of a dated workout has: title, day or
/// days, time, goal, planned duration and instructions.
struct PlanDetailsFields: View {
    /// Which fields a workout has.
    enum Scope {
        /// Planned on a day.
        case dated
        /// A general workout: no day, time or goal.
        case template
        /// Started at once.
        case titleOnly
    }

    @Binding var details: PlanDetails
    /// The days when planning on several; nil is the one date of the details.
    @Binding var days: [CalendarDate]?
    @Binding var dayError: String?
    /// A new workout can be planned on several days.
    let allowsSeveralDays: Bool
    let today: CalendarDate
    let weekStart: WeekStart
    let goals: [IDName]
    let titleError: String?
    let instructionsError: String?
    /// Cardio workouts choose their sport.
    var sport: Binding<Sport>?
    var scope = Scope.dated

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BuilderField(label: "Title", error: titleError) {
                TextField("", text: $details.title.limited(to: PlanDetails.titleLimit))
                    .builderInput()
                    .accessibilityLabel("Title")
                    .accessibilityIdentifier(AccessibilityID.builderTitle)
            }
            if scope == .dated {
                day
                time
            }
            if scope != .titleOnly, let sport {
                sportField(sport)
            }
            if scope == .dated {
                goalField
            }
            if scope != .titleOnly {
                durationAndInstructions
            }
        }
    }

    private var goalField: some View {
        BuilderField(label: "Goal (optional)") {
            Picker("Goal", selection: goal) {
                Text("None").tag(UUID?.none)
                ForEach(goals) { goal in
                    Text(goal.name).tag(UUID?.some(goal.id))
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }

    @ViewBuilder private var durationAndInstructions: some View {
        BuilderField(label: "Planned duration, minutes (optional)") {
            TextField("", text: $details.durationMinutes)
                .keyboardType(.decimalPad)
                .builderInput()
                .accessibilityLabel("Planned duration, minutes")
                .accessibilityIdentifier(AccessibilityID.builderDuration)
        }
        BuilderField(label: "Instructions (optional)", error: instructionsError) {
            TextField("", text: $details.instructions.limited(to: PlanDetails.instructionsLimit), axis: .vertical)
                .lineLimit(2...6)
                .builderInput()
                .accessibilityLabel("Instructions")
                .accessibilityIdentifier(AccessibilityID.builderInstructions)
        }
    }

    private func sportField(_ sport: Binding<Sport>) -> some View {
        BuilderField(label: "Sport") {
            Picker("Sport", selection: sport) {
                ForEach([Sport.run, .bike, .swim, .other], id: \.self) { value in
                    Text(value.rawValue.capitalized).tag(value)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityIdentifier(AccessibilityID.builderSport)
        }
    }

    private var goal: Binding<UUID?> {
        Binding(get: { details.goalId }, set: { details.setGoal($0) })
    }

    @ViewBuilder private var day: some View {
        if allowsSeveralDays, let selected = days {
            BuilderField(label: "Days") {
                DayPickerView(
                    today: today, weekStart: weekStart, openAt: details.date, selected: selected, toggle: toggle)
                Text(DaySelection.countLabel(selected.count))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.foreground)
                if let dayError {
                    Text(dayError)
                        .font(.subheadline)
                        .foregroundStyle(Theme.danger)
                }
                link("Use a single date", identifier: AccessibilityID.builderSingleDay) {
                    dayError = nil
                    days = nil
                }
            }
        } else {
            BuilderField(label: "Date") {
                DatePicker("Date", selection: date, displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.calendar, PickerValues.calendar)
                    .environment(\.timeZone, .gmt)
                if allowsSeveralDays {
                    link("Plan on several days", identifier: AccessibilityID.builderDays) {
                        days = [details.date]
                    }
                }
            }
        }
    }

    private var date: Binding<Date> {
        Binding(
            get: { PickerValues.date(details.date) },
            set: { if let day = PickerValues.calendarDate($0) { details.date = day } })
    }

    private func toggle(_ date: CalendarDate) {
        let result = DaySelection.toggle(date, in: days ?? [])
        dayError = result.error
        days = result.selected
        if let first = result.selected.first { details.date = first }
    }

    private var time: some View {
        BuilderField(label: "Time (optional)") {
            Toggle(
                "Set a time",
                isOn: Binding(get: { !details.time.isEmpty }, set: { details.time = $0 ? "12:00" : "" })
            )
            .tint(Theme.structure)
            .frame(minHeight: 44)
            if !details.time.isEmpty {
                DatePicker("Time", selection: clock, displayedComponents: .hourAndMinute)
                    .environment(\.calendar, PickerValues.calendar)
                    .environment(\.timeZone, .gmt)
            }
        }
    }

    private var clock: Binding<Date> {
        Binding(
            get: { PickerValues.time(details.time) },
            set: { details.time = PickerValues.timeText($0) })
    }

    private func link(_ text: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
    }
}
