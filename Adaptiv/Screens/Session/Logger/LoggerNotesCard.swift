import AdaptivKit
import SwiftUI

/// How the session felt, while it runs and afterwards. Tapping the chosen value clears it.
struct LoggerNotesCard: View {
    let notes: SessionNotesInput
    /// Changes the notes.
    let edit: @MainActor ((inout SessionNotesInput) -> Void) -> Void
    /// The text field lost the keyboard.
    let textLeft: @MainActor () -> Void

    @FocusState private var isTyping: Bool

    init(
        notes: SessionNotesInput, edit: @escaping @MainActor ((inout SessionNotesInput) -> Void) -> Void,
        textLeft: @escaping @MainActor () -> Void = {}
    ) {
        self.notes = notes
        self.edit = edit
        self.textLeft = textLeft
    }

    /// The notes of a running session's log.
    init(log: SessionLog, edit: @escaping @MainActor ((inout SessionNotesInput) -> Void) -> Void) {
        self.init(notes: log.notes, edit: edit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            part("Feeling", notes.feeling == nil ? "Not set" : nil)
            ChoiceBar(options: Self.feelings, selection: value(\.feeling), name: "Feeling")
            part("Fatigue", notes.fatigue.map { word(SessionText.fatigue($0)) } ?? "Not set")
            ChoiceBar(options: Self.levels, selection: value(\.fatigue), name: "Fatigue")
            part("Pain", notes.painLevel.map { word(SessionText.pain($0)) } ?? "Not set")
            ChoiceBar(options: Self.levels, selection: value(\.painLevel), name: "Pain")
            part("Notes", nil)
            TextField(text: general, axis: .vertical) {
                Text("Anything worth remembering").foregroundStyle(Theme.muted)
            }
            .font(.dm(16))
            .lineLimit(4...12)
            .padding(16)
            .background(Theme.soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .focused($isTyping)
            .onChange(of: isTyping) { _, isTyping in
                if !isTyping { textLeft() }
            }
            .accessibilityLabel("Notes")
            .accessibilityIdentifier(AccessibilityID.loggerSessionNotes)
        }
    }

    private static let feelings: [(value: Int, title: String)] = (1...5).map { ($0, SessionText.feeling($0)) }
    private static let levels: [(value: Int, title: String)] = (0...5).map { ($0, "\($0)") }

    /// "Fresh" of "2 · Fresh": the number is chosen right below.
    private func word(_ text: String) -> String { text.components(separatedBy: " · ").last ?? text }

    private func part(_ title: String, _ detail: String?) -> some View {
        SectionTitle(title: title, detail: detail).padding(.top, 14)
    }

    private func value(_ field: WritableKeyPath<SessionNotesInput, Int?> & Sendable) -> Binding<Int?> {
        Binding(get: { notes[keyPath: field] }, set: { new in edit { $0[keyPath: field] = new } })
    }

    private var general: Binding<String> {
        Binding(
            get: { notes.notes ?? "" },
            set: { value in edit { $0.notes = value.isEmpty ? nil : value } }
        ).limited(to: FinishCheck.sessionNote)
    }
}
