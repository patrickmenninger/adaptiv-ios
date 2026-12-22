import SwiftUI

/// The one filled button (`primary` on `on-primary`).
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(Theme.onPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Theme.primary, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
    }
}

extension View {
    /// The web app's soft card: borderless, radius 20.
    func card() -> some View {
        background(Theme.soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// The page background behind a screen's content.
    func screenBackground() -> some View {
        background(Theme.bg.ignoresSafeArea())
    }
}
