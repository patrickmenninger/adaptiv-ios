import AdaptivKit
import SwiftUI

/// "Assign to days": one or several days, then what to do where a workout is already planned.
struct AssignSheet: View {
    let view: TemplateDetailViewData
    let added: (AssignResult) -> Void

    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @Environment(\.dismiss) var dismiss
    @State var model = AssignModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let conflicts = model.conflicts {
                        conflictStep(conflicts)
                    } else {
                        dayStep
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle("Assign to days")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(model.isSaving)
                        .accessibilityIdentifier(AccessibilityID.sheetCancel)
                }
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(model.isSaving)
    }

    // MARK: - Days

    @ViewBuilder private var dayStep: some View {
        let planned = Set(view.upcoming.map(\.scheduledDate))
        DayPickerView(
            today: view.today, weekStart: view.weekStart, openAt: model.days.first ?? view.today,
            selected: model.days, planned: planned, toggle: { model.toggle($0) })
        if !planned.isEmpty {
            Text("A dot marks days where this workout is already planned.")
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
        Text(DaySelection.countLabel(model.days.count))
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.foreground)
        if let error = model.dayError {
            Text(error)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.danger)
        }
        time
        goal
        failureText
        submit(model.isBusy ? (model.isSaving ? "Assigning…" : "Checking…") : "Assign") { check() }
    }

    private var time: some View {
        BuilderField(label: "Time (optional)") {
            Toggle(
                "Set a time",
                isOn: Binding(get: { !model.time.isEmpty }, set: { model.time = $0 ? "12:00" : "" })
            )
            .tint(Theme.structure)
            .frame(minHeight: 44)
            if !model.time.isEmpty {
                DatePicker("Time", selection: clock, displayedComponents: .hourAndMinute)
                    .environment(\.calendar, PickerValues.calendar)
                    .environment(\.timeZone, .gmt)
            }
        }
    }

    private var clock: Binding<Date> {
        Binding(get: { PickerValues.time(model.time) }, set: { model.time = PickerValues.timeText($0) })
    }

    private var goal: some View {
        BuilderField(label: "Goal (optional)") {
            Picker("Goal", selection: $model.goalId) {
                Text("None").tag(UUID?.none)
                ForEach(view.goals) { goal in
                    Text(goal.name).tag(UUID?.some(goal.id))
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }

    // MARK: - Conflicts

    @ViewBuilder private func conflictStep(_ conflicts: [AssignConflictsViewData.Day]) -> some View {
        Text("These days already have a workout")
            .font(.app(.headline))
            .foregroundStyle(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
        ForEach(conflicts, id: \.date) { day in
            conflictDay(day)
        }
        failureText
        Button("Back") { model.back() }
            .font(.app(.subheadline, .medium))
            .frame(maxWidth: .infinity, minHeight: 44)
            .disabled(model.isBusy)
            .accessibilityIdentifier(AccessibilityID.assignBack)
        submit(model.isBusy ? "Assigning…" : "Assign") { assign() }
    }

    private func conflictDay(_ day: AssignConflictsViewData.Day) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(DaySelection.fullDate(day.date))
                .font(.app(.subheadline, .semibold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            tick(
                "Add as an extra workout", isOn: model.choices.isAdding(on: day.date),
                id: AccessibilityID.assignExtra(day.date.description)
            ) {
                model.choices.addInstead(on: day.date)
            }
            ForEach(day.workouts) { workout in
                tick(
                    ReplaceChoices.label(title: workout.title, time: workout.scheduledTime),
                    isOn: model.choices.isTicked(workout.id, on: day.date),
                    id: AccessibilityID.assignReplace(workout.id.uuidString.lowercased())
                ) {
                    model.choices.toggle(workout.id, on: day.date)
                }
            }
        }
    }

    private func tick(_ text: String, isOn: Bool, id: String, toggle: @escaping () -> Void) -> some View {
        Button(action: toggle) {
            HStack(spacing: 10) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isOn ? Theme.structureText : Theme.muted)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    // MARK: - Submitting

    @ViewBuilder private var failureText: some View {
        if let failure = model.failure {
            NoticeView(tone: .error, text: failure)
                .accessibilityIdentifier(AccessibilityID.assignError)
        }
    }

    private func submit(_ label: String, action: @escaping () -> Void) -> some View {
        let isOff = model.isBusy || model.days.isEmpty
        return Button(action: action) {
            Text(label)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(AccentButtonStyle())
        .disabled(isOff)
        .accessibilityIdentifier(AccessibilityID.assignSubmit)
    }

    private func check() {
        guard let dependencies = session.dependencies else { return }
        if let refusal = TemplateRules.assignRefusal(view.template.payload, units: view.units) {
            model.refuse(refusal)
            return
        }
        Task { finish(await model.check(view.template.id, api: dependencies.api, changes: changes)) }
    }

    private func assign() {
        guard let dependencies = session.dependencies else { return }
        Task { finish(await model.assign(view.template.id, api: dependencies.api, changes: changes)) }
    }

    private func finish(_ result: AssignResult?) {
        if let result {
            added(result)
            dismiss()
        } else if let failure = model.failure {
            AccessibilityNotification.Announcement(failure).post()
        }
    }
}
