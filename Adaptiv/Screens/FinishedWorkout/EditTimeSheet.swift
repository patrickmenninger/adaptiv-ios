import AdaptivKit
import SwiftUI

/// Corrects a finished workout's start and active time: the web app's "Edit time".
struct EditTimeSheet: View {
    let sessionId: UUID
    let summary: String

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(\.dismiss) private var dismiss
    @State private var form: EditTimeForm?
    @State private var writer = TimesSaveModel()

    init(sessionId: UUID, editTime: FinishedActions.EditTime) {
        self.sessionId = sessionId
        summary = editTime.summary
        _form = State(
            initialValue: EditTimeForm(
                startedAt: editTime.startedAt, activeDurationS: editTime.activeDurationS,
                timeZone: editTime.timeZone))
    }

    var body: some View {
        // For the keyboard's "Done".
        NavigationStack {
            SheetPage(
                title: "Edit time", subtitle: summary, closeIdentifier: AccessibilityID.sheetCancel,
                isLocked: writer.isSaving
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    if let form {
                        fields(form)
                    }
                }
                .padding(.top, 16)
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { Keyboard.hide() }
                }
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(writer.isSaving)
    }

    /// The picker reads and writes the wall clock of the profile's timezone, not the phone's.
    private func calendar(_ timeZone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZone) ?? .gmt
        return calendar
    }

    private func binding<Value: Sendable>(_ path: WritableKeyPath<EditTimeForm, Value> & Sendable, _ current: EditTimeForm)
        -> Binding<Value>
    {
        Binding(
            get: { (form ?? current)[keyPath: path] },
            set: { form?[keyPath: path] = $0 })
    }

    @ViewBuilder private func fields(_ current: EditTimeForm) -> some View {
        let zoned = calendar(current.timeZone)
        BuilderField(label: "Start time (\(current.timeZone))") {
            DatePicker("Start time", selection: binding(\.start, current))
                .labelsHidden()
                .environment(\.calendar, zoned)
                .environment(\.timeZone, zoned.timeZone)
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityID.editTimeStart)
        }
        BuilderField(label: "Active time (h:mm)") {
            TextField("1:15", text: binding(\.duration, current))
                .keyboardType(.numbersAndPunctuation)
                .autocorrectionDisabled()
                .builderInput()
                .accessibilityLabel("Active time (h:mm)")
                .accessibilityIdentifier(AccessibilityID.editTimeDuration)
        }
        BuilderField(label: "Reason (optional)") {
            TextField("", text: binding(\.reason, current).limited(to: TimeEdit.reasonLimit))
                .builderInput()
                .accessibilityLabel("Reason (optional)")
                .accessibilityIdentifier(AccessibilityID.editTimeReason)
        }
        if let failure = writer.failure {
            NoticeView(tone: .error, text: failure)
                .accessibilityIdentifier(AccessibilityID.sheetError)
        }
        Button(writer.isSaving ? "Saving…" : "Save times") { save() }
            .buttonStyle(.pill(.large))
            .disabled(writer.isSaving)
            .accessibilityIdentifier(AccessibilityID.editTimeSave)
    }

    private func save() {
        guard let form, let dependencies = session.dependencies else { return }
        Keyboard.hide()
        Task {
            if await writer.save(sessionId, form, api: dependencies.api, changes: changes) {
                AccessibilityNotification.Announcement("Times updated.").post()
                dismiss()
            } else if let failure = writer.failure {
                AccessibilityNotification.Announcement(failure).post()
            }
        }
    }
}
