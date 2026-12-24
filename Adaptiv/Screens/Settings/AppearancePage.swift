import AdaptivKit
import SwiftUI

/// The theme of this device, not of the account.
struct AppearancePage: View {
    @AppStorage(ThemeChoice.defaultsKey) private var stored = ThemeChoice.system.rawValue

    var body: some View {
        SettingsScaffold(title: SettingsPage.appearance.title) {
            ForEach([ThemeChoice.system, .light, .dark], id: \.self) { choice in
                let isSelected = choice == ThemeChoice(stored: stored)
                Button {
                    stored = choice.rawValue
                } label: {
                    SettingsLine(title: choice.label, titleColor: isSelected ? Theme.structureText : Theme.foreground) {
                        Icon.check.view(20)
                            .foregroundStyle(Theme.structureText)
                            .opacity(isSelected ? 1 : 0)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("\(AccessibilityID.settingsTheme).\(choice.rawValue)")
            }
            SettingsNote(text: SettingsText.themeHelp)
        }
    }
}
