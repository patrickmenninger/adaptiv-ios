import AdaptivKit
import SwiftUI

/// The card of a popup with one field, its Save and, when there is something to remove, Clear.
struct SettingsFieldPopup: View {
    @Bindable var edit: SettingsEdit
    let label: String
    let placeholder: String
    var unit: String?
    var keyboard = UIKeyboardType.default
    var limit: Int?
    let canClear: Bool
    /// True when the value was saved.
    let save: (String) async -> Bool

    @Environment(SettingsModel.self) var model
    @Environment(\.closePopup) var close
    @FocusState var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField(placeholder, text: text)
                    .font(.dm(28, .light))
                    .foregroundStyle(Theme.foreground)
                    .keyboardType(keyboard)
                    .autocorrectionDisabled(keyboard != .default)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit { commit(edit.text) }
                    .accessibilityLabel(label)
                    .accessibilityIdentifier("settings.field")
                if let unit {
                    Text(unit).font(.dm(16)).foregroundStyle(Theme.muted)
                }
            }
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { Hairline() }
            SettingsMessages(edit: edit, showsSaved: false)
            Button(model.saving == nil ? "Save" : "Saving…") { commit(edit.text) }
                .buttonStyle(.pill(.large))
                .disabled(model.isBusy)
                .locksPopup(model.saving != nil)
                .padding(.top, 14)
                .accessibilityIdentifier(AccessibilityID.settingsSave)
            if canClear {
                SettingsLink(title: "Clear") { commit("") }
                    .disabled(model.isBusy)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier(AccessibilityID.settingsClear)
            }
        }
        .task { isFocused = true }
    }

    private var text: Binding<String> {
        guard let limit else { return $edit.text }
        return $edit.text.limited(to: limit)
    }

    private func commit(_ value: String) {
        guard !model.isBusy else { return }
        Task {
            if await save(value) { close() }
        }
    }
}

/// The card of a popup where one of a few is picked.
struct SettingsChoicePopup<Value: Hashable & Sendable>: View {
    let edit: SettingsEdit
    let options: [(value: Value, title: String)]
    let selected: Value
    let pick: (Value) async -> Bool

    @Environment(SettingsModel.self) var model
    @Environment(\.closePopup) var close

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selected
                Button {
                    Task {
                        if await pick(option.value) { close() }
                    }
                } label: {
                    HStack {
                        Text(option.title)
                            .font(.dm(17, isSelected ? .bold : .regular))
                            .foregroundStyle(isSelected ? Theme.structureText : Theme.foreground)
                        Spacer()
                        if isSelected {
                            Icon.check.view(18).foregroundStyle(Theme.structureText)
                        }
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.isBusy)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("settings.choice.\(option.title.lowercased())")
            }
            SettingsMessages(edit: edit, showsSaved: false)
        }
        .locksPopup(model.saving != nil)
    }
}
