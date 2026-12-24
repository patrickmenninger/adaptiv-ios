import AdaptivKit
import SwiftUI

/// Max heart rate and the thresholds. A tap opens a popup with the one field.
struct TrainingNumbersPage: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(SettingsModel.self) private var model
    @State private var edit = SettingsEdit()
    @State private var number: TrainingNumber?

    var body: some View {
        SettingsScaffold(title: SettingsPage.numbers.title) {
            SettingsData { _ in
                if let draft = model.draft, let fields = model.shown {
                    ForEach(TrainingNumber.allCases, id: \.self) { number in
                        row(number, draft, fields)
                    }
                    SettingsNote(text: SettingsText.thresholdHelp)
                }
            }
            SettingsMessages(edit: edit)
        }
        .refreshesSettings()
        .popup(
            isPresented: Binding(get: { number != nil }, set: { if !$0 { number = nil } }),
            title: number?.title ?? "",
            subtitle: number.flatMap { number in model.draft.map { number.help($0.thresholdUnit) } }
        ) {
            popupCard
        }
    }

    private func row(_ number: TrainingNumber, _ draft: SettingsDraft, _ fields: SettingsFields) -> some View {
        Button {
            edit.begin(draft.fields[keyPath: number.path])
            self.number = number
        } label: {
            SettingsLine(title: number.title) {
                SettingsValue(
                    text: number.display(draft, fields: fields), isSaving: model.saving == number.field)
            }
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .accessibilityIdentifier(identifier(number))
    }

    @ViewBuilder private var popupCard: some View {
        if let number, let draft = model.draft {
            SettingsFieldPopup(
                edit: edit, label: number.title, placeholder: number.placeholder(draft.thresholdUnit),
                unit: number.unit(draft.thresholdUnit),
                keyboard: number.isTime ? .numbersAndPunctuation : .numberPad,
                canClear: !draft.fields[keyPath: number.path].isEmpty
            ) { text in
                await edit.save(number.field, model: model, session: session, changes: changes) {
                    $0[keyPath: number.path] = text
                }
            }
        }
    }

    private func identifier(_ number: TrainingNumber) -> String {
        switch number {
        case .maxHr: AccessibilityID.settingsMaxHr
        case .ftp: AccessibilityID.settingsFtp
        case .css: AccessibilityID.settingsCss
        case .thresholdPace: AccessibilityID.settingsPace
        }
    }
}
