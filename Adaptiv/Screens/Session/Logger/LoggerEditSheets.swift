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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pick two or more exercises. They move next to each other and share one rest after each round.")
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                    ForEach(Array(log.blocks.enumerated()), id: \.element.id) { index, block in
                        if block.supersetId == nil {
                            row(block, place: index + 1)
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle("Create superset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(Array(picked)) }
                        .disabled(picked.count < 2)
                        .accessibilityIdentifier(AccessibilityID.loggerSupersetSave)
                }
            }
        }
        .tint(Theme.structureText)
        .presentationDetents([.medium, .large])
    }

    private func row(_ block: LogBlock, place: Int) -> some View {
        let isOn = picked.contains(block.id)
        return Button {
            picked.formSymmetricDifference([block.id])
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Theme.structureText : Theme.muted)
                Text(log.blockName(block.id))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.loggerSupersetPick(place))
    }
}

/// "Note a change from the plan".
struct LoggerNoteSheet: View {
    @Bindable var edits: LoggerEdits
    let log: SessionLog

    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    labelled("What changed") {
                        Picker("What changed", selection: $edits.note.kind) {
                            ForEach(DeviationKind.noteKinds, id: \.self) { kind in
                                Text(SessionText.deviationLabel(.known(kind))).tag(kind)
                            }
                        }
                        .accessibilityIdentifier(AccessibilityID.loggerNoteKind)
                    }
                    labelled("Exercise (optional)") {
                        Picker("Exercise (optional)", selection: $edits.note.plannedExerciseId) {
                            Text("Whole workout").tag(UUID?.none)
                            ForEach(log.blocks.filter { $0.plannedExerciseId != nil }) { block in
                                Text(log.exerciseName(block.exerciseId)).tag(block.plannedExerciseId)
                            }
                        }
                        .accessibilityIdentifier(AccessibilityID.loggerNoteExercise)
                    }
                    Text("What happened")
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                    TextField("", text: $edits.note.text.limited(to: DeviationRules.maxReason), axis: .vertical)
                        .lineLimit(3...8)
                        .builderInput()
                        .accessibilityLabel("What happened")
                        .accessibilityIdentifier(AccessibilityID.loggerNoteText)
                        .onChange(of: edits.note.text) { edits.noteChanged() }
                    if let error = edits.noteError {
                        Text(error)
                            .font(.app(.footnote))
                            .foregroundStyle(Theme.danger)
                            .accessibilityIdentifier(AccessibilityID.loggerNoteError)
                    }
                    Button {
                        edits.saveNote()
                    } label: {
                        Text("Save note")
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.onPrimary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Theme.primary, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.loggerNoteSave)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle("Note a change from the plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { Keyboard.hide() }
                }
            }
        }
        .tint(Theme.structureText)
    }

    private func labelled<Field: View>(_ text: String, @ViewBuilder _ content: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            content()
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
