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
        BuilderField(label: "Type", error: problems.first(.goalType)) {
            Picker("Type", selection: $form.type) {
                ForEach(GoalForm.types, id: \.self) { type in
                    Text(HomeText.goalTypeLabel(type.rawValue)).tag(type)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityIdentifier(AccessibilityID.goalFormType)
        }
    }

    private var priority: some View {
        BuilderField(label: "Priority", error: problems.first(.priority)) {
            Picker("Priority", selection: $form.priority) {
                if context.offersPrimary {
                    Text("Primary").tag(GoalPriority.primary)
                }
                Text("Secondary").tag(GoalPriority.secondary)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(AccessibilityID.goalFormPriority)
            if let hint {
                Text(hint)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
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
        BuilderField(label: label, error: problems.first(field)) {
            Toggle(
                toggle,
                isOn: Binding(
                    get: { date.wrappedValue != nil },
                    set: { date.wrappedValue = $0 ? context.today : nil })
            )
            .tint(Theme.structure)
            .frame(minHeight: 44)
            if let chosen = date.wrappedValue {
                DatePicker(
                    label,
                    selection: Binding(
                        get: { PickerValues.date(chosen) },
                        set: { if let day = PickerValues.calendarDate($0) { date.wrappedValue = day } }),
                    displayedComponents: .date
                )
                .labelsHidden()
                .environment(\.calendar, PickerValues.calendar)
                .environment(\.timeZone, .gmt)
            }
        }
    }

    private var targets: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Targets (optional)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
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
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var distancePicker: some View {
        BuilderField(label: "Distance", error: problems.first(.distance)) {
            Picker("Distance", selection: $form.distance) {
                Text("5K").tag(RaceDistance.fiveK)
                Text("10K").tag(RaceDistance.tenK)
            }
            .pickerStyle(.segmented)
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
                .font(.subheadline.weight(.medium))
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
                    .font(.subheadline)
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
