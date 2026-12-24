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
        SheetPage(title: "Assign to days", closeIdentifier: AccessibilityID.sheetCancel, isLocked: model.isSaving) {
            VStack(alignment: .leading, spacing: 14) {
                if let conflicts = model.conflicts {
                    conflictStep(conflicts)
                } else {
                    dayStep
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BottomBar {
                if model.conflicts == nil {
                    submit(model.isBusy ? (model.isSaving ? "Assigning…" : "Checking…") : "Assign") { check() }
                } else {
                    submit(model.isBusy ? "Assigning…" : "Assign") { assign() }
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
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
        Text(DaySelection.countLabel(model.days.count))
            .font(.dm(15, .semibold))
            .foregroundStyle(Theme.foreground)
        if let error = model.dayError {
            Text(error)
                .font(.dm(15))
                .foregroundStyle(Theme.danger)
        }
        time
        goal
        failureText
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(
                "Set a time",
                isOn: Binding(get: { !model.time.isEmpty }, set: { model.time = $0 ? "12:00" : "" })
            )
            .font(.dm(16, .medium))
            .tint(Theme.structure)
            .frame(minHeight: 52)
            .overlay(alignment: .top) { Hairline() }
            if !model.time.isEmpty {
                FormLine(label: "Time") {
                    DatePicker("Time", selection: clock, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .environment(\.calendar, PickerValues.calendar)
                        .environment(\.timeZone, .gmt)
                }
            }
        }
    }

    private var clock: Binding<Date> {
        Binding(get: { PickerValues.time(model.time) }, set: { model.time = PickerValues.timeText($0) })
    }

    private var goal: some View {
        FormLine(label: "Goal") {
            Menu {
                Picker("Goal", selection: $model.goalId) {
                    Text("None").tag(UUID?.none)
                    ForEach(view.goals) { goal in
                        Text(goal.name).tag(UUID?.some(goal.id))
                    }
                }
            } label: {
                BlueChoice(text: view.goals.first { $0.id == model.goalId }?.name ?? "None", size: 16)
            }
        }
    }

    // MARK: - Conflicts

    @ViewBuilder private func conflictStep(_ conflicts: [AssignConflictsViewData.Day]) -> some View {
        SectionTitle(title: "These days already have a workout")
        ForEach(conflicts, id: \.date) { day in
            conflictDay(day)
        }
        failureText
        SettingsLink(title: "Back") { model.back() }
            .disabled(model.isBusy)
            .accessibilityIdentifier(AccessibilityID.assignBack)
    }

    private func conflictDay(_ day: AssignConflictsViewData.Day) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(DaySelection.fullDate(day.date))
                .font(.dm(16, .bold))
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
        PickRow(title: text, isOn: isOn, identifier: id, action: toggle)
            .disabled(model.isBusy)
    }

    // MARK: - Submitting

    @ViewBuilder private var failureText: some View {
        if let failure = model.failure {
            NoticeView(tone: .error, text: failure)
                .accessibilityIdentifier(AccessibilityID.assignError)
        }
    }

    private func submit(_ label: String, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .buttonStyle(.pill(.large))
            .disabled(model.isBusy || model.days.isEmpty)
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
