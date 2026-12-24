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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let failure {
                        NoticeView(tone: .error, text: failure)
                            .accessibilityIdentifier(AccessibilityID.milestoneError)
                    }
                    fields
                        .disabled(isSaving)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(isNew ? "Add milestone" : "Edit milestone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if isChanged { isAsking = true } else { dismiss() }
                    }
                    .disabled(isSaving)
                    .accessibilityIdentifier(AccessibilityID.milestoneCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : isNew ? "Add milestone" : "Save") { save() }
                        .disabled(isSaving)
                        .accessibilityIdentifier(AccessibilityID.milestoneSave)
                }
            }
            .alert("Discard changes?", isPresented: $isAsking) {
                Button("Discard", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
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
        BuilderField(label: "Date", error: problems[.date]) {
            DatePicker("Date", selection: date, displayedComponents: .date)
                .labelsHidden()
                .environment(\.calendar, PickerValues.calendar)
                .environment(\.timeZone, .gmt)
        }
        BuilderField(label: "Kind") {
            Picker("Kind", selection: $form.kind) {
                ForEach(MilestoneForm.kinds, id: \.self) { kind in
                    Text(GoalText.capitalized(kind.rawValue)).tag(kind)
                }
            }
            .pickerStyle(.segmented)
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
