import AdaptivKit
import SwiftUI

/// The fields of the goal form.
struct GoalFormFields: View {
    @Binding var form: GoalForm
    let context: GoalFormContext
    let problems: GoalFormProblems

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            name
            type
            priority
            day("Start date (optional)", toggle: "Set a start date", date: $form.startDate, field: .startDate)
            day("Target date (optional)", toggle: "Set a target date", date: $form.targetDate, field: .targetDate)
            if GoalForm.hasTargets(form.type) {
                targets
            }
            notes
        }
    }

    private var name: some View {
        BuilderField(label: "Name", error: problems.first(.name)) {
            TextField("", text: $form.name.limited(to: GoalForm.nameLimit))
                .builderInput()
                .accessibilityLabel("Name")
                .accessibilityIdentifier(AccessibilityID.goalFormName)
        }
    }

    private var type: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Type").font(.dm(16, .medium)).foregroundStyle(Theme.foreground)
                Spacer(minLength: 12)
                Menu {
                    Picker("Type", selection: $form.type) {
                        ForEach(GoalForm.types, id: \.self) { type in
                            Text(HomeText.goalTypeLabel(type.rawValue)).tag(type)
                        }
                    }
                } label: {
                    BlueChoice(text: HomeText.goalTypeLabel(form.type.rawValue), size: 16)
                }
                .accessibilityIdentifier(AccessibilityID.goalFormType)
            }
            .frame(minHeight: 44)
            problem(.goalType)
        }
    }

    private var priority: some View {
        BuilderField(label: "Priority", error: problems.first(.priority)) {
            ChoiceBar(
                options: (context.offersPrimary ? [(value: GoalPriority.primary, title: "Primary")] : [])
                    + [(value: GoalPriority.secondary, title: "Secondary")],
                selection: Binding(get: { form.priority }, set: { if let value = $0 { form.priority = value } }),
                name: "Priority"
            )
            .accessibilityIdentifier(AccessibilityID.goalFormPriority)
            if let hint {
                Text(hint)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    @ViewBuilder private func problem(_ field: GoalFormField) -> some View {
        if let message = problems.first(field) {
            Text(message).font(.dm(14)).foregroundStyle(Theme.danger)
        }
    }

    /// Not shown while a date has a message of its own.
    private var hint: String? {
        if problems.first(.startDate) != nil || problems.first(.targetDate) != nil { return nil }
        let text = form.primaryHint(context)
        return text.isEmpty ? nil : text
    }

    private func day(
        _ label: String, toggle: String, date: Binding<CalendarDate?>, field: GoalFormField
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(
                toggle,
                isOn: Binding(
                    get: { date.wrappedValue != nil },
                    set: { date.wrappedValue = $0 ? context.today : nil })
            )
            .font(.dm(16, .medium))
            .foregroundStyle(Theme.foreground)
            .tint(Theme.structure)
            .frame(minHeight: 52)
            if let chosen = date.wrappedValue {
                FormLine(label: label.replacingOccurrences(of: " (optional)", with: "")) {
                    DatePicker(
                        label,
                        selection: Binding(
                            get: { PickerValues.date(chosen) },
                            set: { if let day = PickerValues.calendarDate($0) { date.wrappedValue = day } }),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .pickerCalendar()
                }
            }
            problem(field)
        }
        .overlay(alignment: .top) { Hairline() }
    }

    private var targets: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Targets (optional)")
            if form.type == .fiveToTenK {
                distancePicker
            }
            if form.type == .cyclingEvent {
                distanceField
            }
            if GoalForm.hasFinishTime(form.type) {
                finishTime
            }
            if form.type == .strength {
                ForEach(form.lifts.indices, id: \.self) { index in
                    lift(index)
                }
            }
        }
        .padding(.top, 8)
    }

    private var distancePicker: some View {
        BuilderField(label: "Distance", error: problems.first(.distance)) {
            ChoiceBar(
                options: [(value: RaceDistance.fiveK, title: "5K"), (value: RaceDistance.tenK, title: "10K")],
                selection: Binding(get: { form.distance }, set: { if let value = $0 { form.distance = value } }),
                name: "Distance")
        }
    }

    private var distanceField: some View {
        let label = "Distance (\(context.distanceUnit.rawValue))"
        return BuilderField(label: label, error: problems.first(.distanceKm)) {
            TextField("", text: $form.distanceText)
                .keyboardType(.decimalPad)
                .builderInput()
                .accessibilityLabel(label)
                .accessibilityIdentifier(AccessibilityID.goalFormDistance)
        }
    }

    private var finishTime: some View {
        BuilderField(label: "Target finish time (h:mm:ss)", error: problems.first(.finishTime)) {
            TextField("3:30:00", text: $form.finishTime)
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                .builderInput()
                .accessibilityLabel("Target finish time")
                .accessibilityIdentifier(AccessibilityID.goalFormFinishTime)
        }
    }

    private func lift(_ index: Int) -> some View {
        let number = index + 1
        return VStack(alignment: .leading, spacing: 4) {
            Text("Lift \(number)")
                .font(.dm(16, .semibold))
                .foregroundStyle(Theme.foreground)
            TextField("Exercise", text: $form.lifts[index].name.limited(to: GoalForm.nameLimit))
                .builderInput()
                .accessibilityLabel("Lift \(number) exercise")
            HStack(spacing: 8) {
                TextField(context.weightUnit.rawValue, text: $form.lifts[index].weight)
                    .keyboardType(.decimalPad)
                    .builderInput()
                    .accessibilityLabel("Lift \(number) weight (\(context.weightUnit.rawValue))")
                TextField("reps", text: $form.lifts[index].reps)
                    .keyboardType(.numberPad)
                    .builderInput()
                    .accessibilityLabel("Lift \(number) reps")
            }
            ForEach(Array(problems[.lift(index)].enumerated()), id: \.offset) { message in
                Text(message.element)
                    .font(.dm(14))
                    .foregroundStyle(Theme.danger)
            }
        }
    }

    private var notes: some View {
        BuilderField(label: "Notes (optional)", error: problems.first(.notes)) {
            TextField("", text: $form.notes.limited(to: GoalForm.notesLimit), axis: .vertical)
                .lineLimit(3...8)
                .builderInput()
                .accessibilityLabel("Notes")
        }
    }
}
