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
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                HStack {
                    CircleButton(icon: .close, label: "Cancel", identifier: AccessibilityID.timezoneCancel) {
                        dismiss()
                    }
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Time zone")
                        .font(.dm(26, .bold))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    SearchField(prompt: "Search", text: $query, identifier: "settings.timezoneSearch")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        SettingsLink(title: "Use this device's timezone") {
                            pick(TimeZone.current.identifier)
                            dismiss()
                        }
                        .accessibilityIdentifier(AccessibilityID.settingsDeviceTimezone)
                        ForEach(TimezoneChoices.matching(query, in: names), id: \.self) { name in
                            row(name)
                        }
                    }
                    .padding(.horizontal, 22)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
        }
    }

    private func row(_ name: String) -> some View {
        Button {
            pick(name)
            dismiss()
        } label: {
            HStack {
                Text(name)
                    .font(.dm(16, name == selected ? .bold : .regular))
                    .foregroundStyle(name == selected ? Theme.structureText : Theme.foreground)
                Spacer()
                if name == selected {
                    Icon.check.view(18).foregroundStyle(Theme.structureText)
                }
            }
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(name == selected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.timezoneRow(name))
    }
}
