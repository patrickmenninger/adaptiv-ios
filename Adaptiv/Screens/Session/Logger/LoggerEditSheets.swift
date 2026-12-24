import AdaptivKit
import SwiftUI

/// "Create superset": two or more of the exercises that are in none.
struct LoggerSupersetSheet: View {
    let log: SessionLog
    let save: ([UUID]) -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dismiss) var dismiss
    @State var picked: Set<UUID> = []

    var body: some View {
        SheetPage(
            title: "Create superset", closeIdentifier: "superset.cancel",
            trailing: {
                Button("Save") { save(Array(picked)) }
                    .buttonStyle(.pill())
                    .disabled(picked.count < 2)
                    .accessibilityIdentifier(AccessibilityID.loggerSupersetSave)
            }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Pick two or more exercises. They move next to each other and share one rest after each round.")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                ForEach(Array(log.blocks.enumerated()), id: \.element.id) { index, block in
                    if block.supersetId == nil {
                        row(block, place: index + 1)
                    }
                }
            }
        }
        .tint(Theme.structureText)
        .presentationDetents([.medium, .large])
    }

    private func row(_ block: LogBlock, place: Int) -> some View {
        PickRow(
            title: log.blockName(block.id), isOn: picked.contains(block.id),
            identifier: AccessibilityID.loggerSupersetPick(place)
        ) {
            picked.formSymmetricDifference([block.id])
        }
    }
}

/// "Note a change from the plan".
struct LoggerNoteSheet: View {
    @Bindable var edits: LoggerEdits
    let log: SessionLog

    @Environment(\.dismiss) var dismiss

    var body: some View {
        // For the keyboard's "Done".
        NavigationStack {
            SheetPage(title: "Note a change from the plan", closeLabel: "Close", closeIdentifier: "note.close") {
                VStack(alignment: .leading, spacing: 14) {
                    choice(
                        "What changed", value: SessionText.deviationLabel(.known(edits.note.kind)),
                        identifier: AccessibilityID.loggerNoteKind
                    ) {
                        Picker("What changed", selection: $edits.note.kind) {
                            ForEach(DeviationKind.noteKinds, id: \.self) { kind in
                                Text(SessionText.deviationLabel(.known(kind))).tag(kind)
                            }
                        }
                    }
                    choice("Exercise (optional)", value: exerciseName, identifier: AccessibilityID.loggerNoteExercise) {
                        Picker("Exercise (optional)", selection: $edits.note.plannedExerciseId) {
                            Text("Whole workout").tag(UUID?.none)
                            ForEach(log.blocks.filter { $0.plannedExerciseId != nil }) { block in
                                Text(log.exerciseName(block.exerciseId)).tag(block.plannedExerciseId)
                            }
                        }
                    }
                    BuilderField(label: "What happened", error: nil) {
                        TextField("", text: $edits.note.text.limited(to: DeviationRules.maxReason), axis: .vertical)
                            .lineLimit(2...8)
                            .builderInput()
                            .accessibilityLabel("What happened")
                            .accessibilityIdentifier(AccessibilityID.loggerNoteText)
                            .onChange(of: edits.note.text) { edits.noteChanged() }
                    }
                    if let error = edits.noteError {
                        Text(error)
                            .font(.dm(14))
                            .foregroundStyle(Theme.danger)
                            .accessibilityIdentifier(AccessibilityID.loggerNoteError)
                    }
                    Button("Save note") { edits.saveNote() }
                        .buttonStyle(.pill(.large))
                        .accessibilityIdentifier(AccessibilityID.loggerNoteSave)
                }
                .padding(.top, 14)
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
    }

    private var exerciseName: String {
        log.blocks.first { $0.plannedExerciseId != nil && $0.plannedExerciseId == edits.note.plannedExerciseId }
            .map { log.exerciseName($0.exerciseId) } ?? "Whole workout"
    }

    private func choice<Options: View>(
        _ label: String, value: String, identifier: String, @ViewBuilder _ options: () -> Options
    ) -> some View {
        FormLine(label: label) {
            Menu {
                options()
            } label: {
                BlueChoice(text: value, size: 16)
            }
            .accessibilityIdentifier(identifier)
        }
    }
}
