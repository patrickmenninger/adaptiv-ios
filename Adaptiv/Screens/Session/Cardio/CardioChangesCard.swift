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
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Keyboard.hide()
                isOpen.toggle()
            } label: {
                HStack {
                    Text("Add a note about a change")
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.app(.footnote, .bold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Open" : "Closed")
            .accessibilityIdentifier(AccessibilityID.cardioNoteToggle)
            if isOpen {
                fields
            }
        }
        .padding(12)
        .card()
    }

    @ViewBuilder private var fields: some View {
        BuilderField(label: "What changed") {
            Picker("What changed", selection: $kind) {
                ForEach(DeviationKind.noteKinds, id: \.self) { kind in
                    Text(SessionText.deviationLabel(.known(kind))).tag(kind)
                }
            }
            .accessibilityIdentifier(AccessibilityID.loggerNoteKind)
        }
        BuilderField(label: "What happened") {
            TextField("", text: $note.limited(to: DeviationRules.maxReason), axis: .vertical)
                .lineLimit(3...8)
                .builderInput()
                .accessibilityLabel("What happened")
                .accessibilityIdentifier(AccessibilityID.loggerNoteText)
                .onChange(of: note) { error = nil }
        }
        if let error {
            Text(error)
                .font(.app(.footnote))
                .foregroundStyle(Theme.danger)
                .accessibilityIdentifier(AccessibilityID.loggerNoteError)
        }
        Button {
            save()
        } label: {
            Text("Save note")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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
