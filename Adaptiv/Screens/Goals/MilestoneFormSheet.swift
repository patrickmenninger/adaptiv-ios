import AdaptivKit
import SwiftUI

/// Add or edit a milestone. Nothing typed is lost on an error, and closing with changes asks first.
struct MilestoneFormSheet: View {
    private let isNew: Bool
    private let targetDate: CalendarDate?
    private let send: @MainActor (MilestoneBody) async -> GoalWriteModel.Outcome
    /// Called once it is saved, with what to say about it, as the sheet closes.
    private let saved: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var form: MilestoneForm
    @State private var initial: MilestoneForm
    @State private var problems: [MilestoneForm.Field: String] = [:]
    @State private var failure: String?
    @State private var isSaving = false
    @State private var isAsking = false

    init(
        isNew: Bool, form: MilestoneForm, targetDate: CalendarDate?,
        send: @escaping @MainActor (MilestoneBody) async -> GoalWriteModel.Outcome,
        saved: @escaping @MainActor (String) -> Void
    ) {
        self.isNew = isNew
        self.targetDate = targetDate
        self.send = send
        self.saved = saved
        _form = State(initialValue: form)
        _initial = State(initialValue: form)
    }

    private var isChanged: Bool { form != initial }

    var body: some View {
        SheetPage(
            title: isNew ? "Add milestone" : "Edit milestone", closeIdentifier: AccessibilityID.milestoneCancel,
            isLocked: isSaving,
            close: {
                if isChanged { isAsking = true } else { dismiss() }
            },
            trailing: {
                Button(isSaving ? "Saving…" : isNew ? "Add milestone" : "Save") { save() }
                    .buttonStyle(.pill())
                    .disabled(isSaving)
                    .accessibilityIdentifier(AccessibilityID.milestoneSave)
            }
        ) {
            VStack(alignment: .leading, spacing: 16) {
                if let failure {
                    NoticeView(tone: .error, text: failure)
                        .accessibilityIdentifier(AccessibilityID.milestoneError)
                }
                fields
                    .disabled(isSaving)
            }
            .padding(.top, 16)
        }
        .alert("Discard changes?", isPresented: $isAsking) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isSaving || isChanged)
        .onChange(of: form.name) { problems[.name] = nil }
        .onChange(of: form.date) { problems[.date] = nil }
        .onChange(of: form.notes) { problems[.notes] = nil }
    }

    @ViewBuilder private var fields: some View {
        BuilderField(label: "Name", error: problems[.name]) {
            TextField("", text: $form.name.limited(to: GoalForm.nameLimit))
                .builderInput()
                .accessibilityLabel("Name")
                .accessibilityIdentifier(AccessibilityID.milestoneName)
        }
        FormLine(label: "Date") {
            DatePicker("Date", selection: date, displayedComponents: .date)
                .labelsHidden()
                .pickerCalendar()
        }
        if let message = problems[.date] {
            Text(message).font(.dm(14)).foregroundStyle(Theme.danger)
        }
        BuilderField(label: "Kind") {
            ChoiceBar(
                options: MilestoneForm.kinds.map { (value: $0, title: GoalText.capitalized($0.rawValue)) },
                selection: Binding(get: { form.kind }, set: { if let value = $0 { form.kind = value } }),
                name: "Kind")
        }
        BuilderField(label: "Notes (optional)", error: problems[.notes]) {
            TextField("", text: $form.notes.limited(to: GoalForm.notesLimit), axis: .vertical)
                .lineLimit(2...6)
                .builderInput()
                .accessibilityLabel("Notes")
        }
    }

    private var date: Binding<Date> {
        Binding(
            get: { PickerValues.date(form.date) },
            set: { if let day = PickerValues.calendarDate($0) { form.date = day } })
    }

    private func save() {
        Keyboard.hide()
        failure = nil
        problems = form.problems(goalTargetDate: targetDate)
        guard let body = form.body(goalTargetDate: targetDate) else {
            failure = GoalForm.fixFields
            AccessibilityNotification.Announcement(GoalForm.fixFields).post()
            return
        }
        isSaving = true
        Task {
            switch await send(body) {
            case .done(let message):
                saved(message)
                dismiss()
            case .failed(let message):
                failure = message
            case .ignored:
                break
            }
            isSaving = false
        }
    }
}
