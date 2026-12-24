import AdaptivKit
import SwiftUI

/// Weight, distance and pace, each one of two. A tap saves.
struct UnitsPage: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(SettingsModel.self) private var model
    @State private var edit = SettingsEdit()

    var body: some View {
        SettingsScaffold(title: SettingsPage.units.title) {
            SettingsData { _ in
                if let fields = model.shown {
                    row(
                        "Weight", .weightUnit, identifier: AccessibilityID.settingsWeightUnit,
                        options: [(.kg, "kg"), (.lb, "lb")], selected: fields.weightUnit
                    ) { unit in { $0.weightUnit = unit } }
                    row(
                        "Distance", .distanceUnit, identifier: AccessibilityID.settingsDistanceUnit,
                        options: [(.km, "km"), (.mi, "mi")], selected: fields.distanceUnit
                    ) { unit in { $0.distanceUnit = unit } }
                    row(
                        "Pace", .paceUnit, identifier: AccessibilityID.settingsPaceUnit,
                        options: [(.km, "/km"), (.mi, "/mi")], selected: fields.paceUnit
                    ) { unit in { $0.paceUnit = unit } }
                }
            }
            SettingsMessages(edit: edit)
        }
        .refreshesSettings()
    }

    private func row<Unit: Hashable & Sendable>(
        _ title: String, _ field: SettingsField, identifier: String, options: [(value: Unit, title: String)],
        selected: Unit, change: @escaping (Unit) -> (inout SettingsFields) -> Void
    ) -> some View {
        SettingsLine(title: title, height: 60) {
            HStack(spacing: 2) {
                if model.saving == field {
                    ProgressView().accessibilityLabel("Saving…")
                }
                ForEach(options, id: \.value) { option in
                    let isSelected = option.value == selected
                    Button {
                        guard !isSelected else { return }
                        Task {
                            await edit.save(
                                field, model: model, session: session, changes: changes, change(option.value))
                        }
                    } label: {
                        Text(option.title)
                            .font(.dm(16, isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? Theme.structureText : Theme.muted)
                            .padding(.horizontal, 14)
                            .frame(minWidth: 52, minHeight: 34)
                            .background(isSelected ? Theme.pill : .clear, in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isBusy)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("\(identifier).\(option.title.filter(\.isLetter))")
                }
            }
            .padding(.trailing, -14)
        }
    }
}
