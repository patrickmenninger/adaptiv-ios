import AdaptivKit
import SwiftUI

/// The timezone names, searchable.
struct TimezonePickerSheet: View {
    let selected: String
    let pick: (String) -> Void
    private let names: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    /// - Parameter stored: The saved name, offered even if this device does not know it.
    init(stored: String, selected: String, pick: @escaping (String) -> Void) {
        self.selected = selected
        self.pick = pick
        names = TimezoneChoices.list(
            known: TimeZone.knownTimeZoneIdentifiers,
            extra: [stored, selected, TimeZone.current.identifier])
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    Button("Use this device's timezone") {
                        pick(TimeZone.current.identifier)
                        dismiss()
                    }
                    .foregroundStyle(Theme.structureText)
                    .accessibilityIdentifier(AccessibilityID.settingsDeviceTimezone)
                    ForEach(TimezoneChoices.matching(query, in: names), id: \.self) { name in
                        row(name)
                    }
                }
                .onAppear { proxy.scrollTo(selected, anchor: .center) }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
            .autocorrectionDisabled()
            .navigationTitle("Time zone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.timezoneCancel)
                }
            }
        }
    }

    private func row(_ name: String) -> some View {
        Button {
            pick(name)
            dismiss()
        } label: {
            HStack {
                Text(name)
                    .foregroundStyle(Theme.foreground)
                Spacer()
                if name == selected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Theme.structureText)
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(name == selected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.timezoneRow(name))
    }
}
