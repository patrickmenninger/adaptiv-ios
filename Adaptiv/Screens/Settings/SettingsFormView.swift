import AdaptivKit
import SwiftUI

/// The fields of the web app's settings form and its Save button.
struct SettingsFormView: View {
    let model: SettingsModel
    let save: () -> Void
    let reload: () -> Void

    // Not private, or the memberwise initializer would be.
    @State var isPickingTimezone = false

    var body: some View {
        if let draft = model.draft {
            VStack(alignment: .leading, spacing: 16) {
                Group {
                    fields(draft)
                }
                .disabled(model.isBusy)
                messages
                saveButton
            }
            .padding(16)
            .card()
            .sheet(isPresented: $isPickingTimezone) {
                TimezonePickerSheet(stored: draft.base.timezone, selected: draft.fields.timezone) {
                    model.edit(\.timezone, $0)
                }
            }
        }
    }

    @ViewBuilder private func fields(_ draft: SettingsDraft) -> some View {
        text(
            "Display name", \.displayName, .displayName, identifier: AccessibilityID.settingsName,
            limit: SettingsDraft.nameLimit)
        timezone(draft)
        picker(
            "Week starts on", \.weekStart, .weekStart, identifier: AccessibilityID.settingsWeekStart,
            options: WeekStart.allCases, help: SettingsText.weekStartHelp, label: SettingsText.weekday)
        picker(
            "Weight unit", \.weightUnit, .weightUnit, identifier: AccessibilityID.settingsWeightUnit,
            options: WeightUnit.allCases, label: SettingsText.weightUnit)
        picker(
            "Distance unit", \.distanceUnit, .distanceUnit, identifier: AccessibilityID.settingsDistanceUnit,
            options: DistanceUnit.allCases, label: SettingsText.distanceUnit)
        picker(
            "Pace unit", \.paceUnit, .paceUnit, identifier: AccessibilityID.settingsPaceUnit,
            options: PaceUnit.profileUnits, label: SettingsText.paceUnit)
        text(
            "Max heart rate (bpm)", \.maxHr, .maxHr, identifier: AccessibilityID.settingsMaxHr,
            keyboard: .numberPad, help: SettingsText.maxHrHelp)
        VStack(alignment: .leading, spacing: 4) {
            Text("Training thresholds")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(SettingsText.thresholdHelp)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
        text("FTP (watts)", \.ftp, .ftp, identifier: AccessibilityID.settingsFtp, keyboard: .numberPad)
        // Times need a colon, which the number pad lacks.
        text(
            "Critical swim speed, CSS (m:ss per 100 m)", \.css, .css, identifier: AccessibilityID.settingsCss,
            placeholder: "1:45", keyboard: .numbersAndPunctuation)
        text(
            "Running lactate threshold pace (m:ss per \(draft.thresholdUnit.rawValue))", \.thresholdPace,
            .thresholdPace, identifier: AccessibilityID.settingsPace,
            placeholder: draft.thresholdUnit == .mi ? "7:30" : "4:40", keyboard: .numbersAndPunctuation)
    }

    private func binding<Value: Equatable & Sendable>(
        _ field: any WritableKeyPath<SettingsFields, Value> & Sendable, _ fallback: Value
    ) -> Binding<Value> {
        Binding(
            get: { model.draft?.fields[keyPath: field] ?? fallback },
            set: { model.edit(field, $0) })
    }

    private func text(
        _ label: String, _ field: any WritableKeyPath<SettingsFields, String> & Sendable, _ name: SettingsField,
        identifier: String, placeholder: String = "", keyboard: UIKeyboardType = .default, limit: Int? = nil,
        help: String? = nil
    ) -> some View {
        let value = binding(field, "")
        return BuilderField(label: label, error: model.problems[name]) {
            TextField(placeholder, text: limit.map { value.limited(to: $0) } ?? value)
                .keyboardType(keyboard)
                .autocorrectionDisabled(keyboard != .default)
                .builderInput()
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier)
            helpText(help)
        }
    }

    private func picker<Value: Hashable & Sendable>(
        _ label: String, _ field: any WritableKeyPath<SettingsFields, Value> & Sendable, _ name: SettingsField,
        identifier: String, options: [Value], help: String? = nil, label title: @escaping (Value) -> String
    ) -> some View {
        BuilderField(label: label, error: model.problems[name]) {
            if let current = model.draft?.fields[keyPath: field] {
                Picker(label, selection: binding(field, current)) {
                    ForEach(options, id: \.self) { option in
                        Text(title(option)).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(minHeight: 44)
                .accessibilityIdentifier(identifier)
            }
            helpText(help)
        }
    }

    @ViewBuilder private func helpText(_ help: String?) -> some View {
        if let help {
            Text(help)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
    }

    private func timezone(_ draft: SettingsDraft) -> some View {
        BuilderField(label: "Timezone", error: model.problems[.timezone]) {
            Button {
                Keyboard.hide()
                isPickingTimezone = true
            } label: {
                HStack {
                    Text(draft.fields.timezone)
                        .foregroundStyle(Theme.foreground)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .builderInput()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Timezone, \(draft.fields.timezone)")
            .accessibilityIdentifier(AccessibilityID.settingsTimezone)
            Button("Use this device's timezone") {
                model.edit(\.timezone, TimeZone.current.identifier)
            }
            .multilineTextAlignment(.leading)
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .accessibilityIdentifier(AccessibilityID.settingsDeviceTimezone)
        }
    }

    @ViewBuilder private var messages: some View {
        if let status = model.status {
            Text(status)
                .font(.app(.subheadline))
                .foregroundStyle(model.isStatusError ? Theme.danger : Theme.muted)
                .accessibilityIdentifier(AccessibilityID.settingsStatus)
        }
        if let failure = model.failure {
            VStack(alignment: .leading, spacing: 4) {
                NoticeView(
                    tone: .error,
                    text: ([failure.message] + failure.details.map { "• \($0)" }).joined(separator: "\n")
                )
                .accessibilityIdentifier(AccessibilityID.settingsError)
                if failure.canReload {
                    Button("Reload", action: reload)
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.structureText)
                        .frame(minHeight: 44)
                        .disabled(model.isBusy)
                        .accessibilityIdentifier(AccessibilityID.settingsReload)
                }
            }
        }
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(model.isSaving ? "Saving…" : "Save")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .opacity(model.isBusy ? 0.5 : 1)
        .accessibilityIdentifier(AccessibilityID.settingsSave)
    }
}
