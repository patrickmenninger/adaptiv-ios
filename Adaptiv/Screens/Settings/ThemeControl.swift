import AdaptivKit
import SwiftUI

/// The theme of this device, not of the account.
struct ThemeControl: View {
    @AppStorage(ThemeChoice.defaultsKey) private var stored = ThemeChoice.system.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Theme")
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            Text(SettingsText.themeHelp)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            Picker("Theme", selection: choice) {
                ForEach(ThemeChoice.allCases, id: \.self) { choice in
                    Text(choice.label).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .padding(.top, 8)
            .accessibilityIdentifier(AccessibilityID.settingsTheme)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var choice: Binding<ThemeChoice> {
        Binding(get: { ThemeChoice(stored: stored) }, set: { stored = $0.rawValue })
    }
}
