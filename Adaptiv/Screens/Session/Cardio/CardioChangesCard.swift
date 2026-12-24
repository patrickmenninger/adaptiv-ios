import AdaptivKit
import SwiftUI

/// "Add a note about a change" and the recorded changes. Changes to steps are read only.
struct CardioChangesCard: View {
    let changes: [LogChange]
    /// - Returns: whether the note was recorded.
    let add: (DeviationKind, String) -> Bool
    let delete: (LogChange) -> Void

    // Not private: a private property would make the memberwise initializer private.
    @State var isOpen = false
    @State var kind: DeviationKind = DeviationKind.noteKinds.first ?? .other
    @State var note = ""
    @State var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            form
            if !changes.isEmpty {
                LoggerChangesList(changes: changes, delete: delete)
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Keyboard.hide()
                isOpen.toggle()
            } label: {
                HStack {
                    Text("Add a note about a change")
                        .font(.dm(16, .medium))
                        .foregroundStyle(Theme.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    (isOpen ? Icon.chevronUp : Icon.chevronDown).view(16)
                        .foregroundStyle(Theme.structureText)
                }
                .frame(minHeight: 48)
                .overlay(alignment: .bottom) { Hairline() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Open" : "Closed")
            .accessibilityIdentifier(AccessibilityID.cardioNoteToggle)
            if isOpen {
                fields
            }
        }
    }

    @ViewBuilder private var fields: some View {
        FormLine(label: "What changed") {
            Menu {
                Picker("What changed", selection: $kind) {
                    ForEach(DeviationKind.noteKinds, id: \.self) { kind in
                        Text(SessionText.deviationLabel(.known(kind))).tag(kind)
                    }
                }
            } label: {
                BlueChoice(text: SessionText.deviationLabel(.known(kind)), size: 16)
            }
            .accessibilityIdentifier(AccessibilityID.loggerNoteKind)
        }
        BuilderField(label: "What happened") {
            TextField("", text: $note.limited(to: DeviationRules.maxReason), axis: .vertical)
                .lineLimit(2...8)
                .builderInput()
                .accessibilityLabel("What happened")
                .accessibilityIdentifier(AccessibilityID.loggerNoteText)
                .onChange(of: note) { error = nil }
        }
        if let error {
            Text(error)
                .font(.dm(14))
                .foregroundStyle(Theme.danger)
                .accessibilityIdentifier(AccessibilityID.loggerNoteError)
        }
        Button("Save note") { save() }
            .buttonStyle(.pill(.largeQuiet))
            .accessibilityIdentifier(AccessibilityID.loggerNoteSave)
    }

    private func save() {
        Keyboard.hide()
        guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            error = "Describe the change."
            return
        }
        if add(kind, note) {
            note = ""
            error = nil
        } else {
            error = "Could not save the note."
        }
    }
}
