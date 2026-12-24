import AdaptivKit
import SwiftUI
import UIKit

/// The results typed by hand: saved on their own, when Save results is pressed. What was typed stays
/// until the server has it.
struct CardioResultsCard: View {
    let model: any CardioResultsEditing
    @Binding var isOpen: Bool
    var title = "Results (optional)"
    let save: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            toggle
            if isOpen {
                Text(CardioText.resultsHint)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
                fields
                saveButton
                if let status = model.resultsStatus {
                    Text(status.text)
                        .font(.dm(15))
                        .foregroundStyle(status == .saved ? Theme.structureText : Theme.danger)
                        .accessibilityIdentifier(AccessibilityID.cardioResultsStatus)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var toggle: some View {
        Button {
            Keyboard.hide()
            isOpen.toggle()
        } label: {
            HStack {
                Text(title)
                    .font(.dm(18, .bold))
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
        .accessibilityIdentifier(AccessibilityID.cardioResultsToggle)
    }

    private var distanceTitle: String { "Distance (\(model.resultsUnit.rawValue))" }

    @ViewBuilder private var fields: some View {
        field("Duration (h:mm:ss)", "duration", \.duration, keyboard: .numbersAndPunctuation, placeholder: "45:30")
        field(distanceTitle, "distance", \.distance, keyboard: .decimalPad)
        field("Avg HR (bpm)", "avgHr", \.avgHr)
        field("Max HR (bpm)", "maxHr", \.maxHr)
        field("Avg power (W)", "avgPower", \.avgPower)
        field("Avg cadence", "avgCadence", \.avgCadence)
        field("Elevation gain (m)", "elevation", \.elevationGain, keyboard: .decimalPad)
        BuilderField(label: "Result notes") {
            TextField("", text: text(\.notes).limited(to: CardioResultsForm.notesLimit), axis: .vertical)
                .lineLimit(2...6)
                .builderInput()
                .accessibilityLabel("Result notes")
                .accessibilityIdentifier(AccessibilityID.cardioResult("notes"))
        }
    }

    private func text(_ path: WritableKeyPath<CardioResultsForm, String> & Sendable) -> Binding<String> {
        let model = model
        return Binding(
            get: { model.resultsForm[keyPath: path] },
            set: { value in
                var form = model.resultsForm
                form[keyPath: path] = value
                model.setResults(form)
            })
    }

    private func field(
        _ label: String, _ id: String, _ path: WritableKeyPath<CardioResultsForm, String> & Sendable,
        keyboard: UIKeyboardType = .numberPad, placeholder: String = ""
    ) -> some View {
        BuilderField(label: label) {
            TextField(placeholder, text: text(path))
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .builderInput()
                .accessibilityLabel(label)
                .accessibilityIdentifier(AccessibilityID.cardioResult(id))
        }
    }

    private var saveButton: some View {
        let isOff = model.isSavingResults || !model.canSaveResults
        return VStack(alignment: .leading, spacing: 4) {
            Button(model.isSavingResults ? "Saving…" : "Save results", action: save)
                .buttonStyle(.pill(.large))
                .disabled(isOff)
                .accessibilityIdentifier(AccessibilityID.cardioSaveResults)
            if !model.canSaveResults {
                Text("Results can be saved once the workout has loaded.")
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}
