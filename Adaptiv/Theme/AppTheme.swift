import AdaptivKit
import SwiftUI
import UIKit

/// Sets the chosen theme on the window, which sheets, alerts and the keyboard follow too.
/// `preferredColorScheme` does not reliably return presented views to the system's appearance.
private struct WindowTheme: UIViewRepresentable {
    let choice: ThemeChoice

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified {
            didSet { apply() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            window?.overrideUserInterfaceStyle = style
        }
    }

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        switch choice {
        case .system: view.style = .unspecified
        case .dark: view.style = .dark
        case .light: view.style = .light
        }
    }
}

private struct AppTheme: ViewModifier {
    @AppStorage(ThemeChoice.defaultsKey) private var stored = ThemeChoice.system.rawValue

    func body(content: Content) -> some View {
        content.background(WindowTheme(choice: ThemeChoice(stored: stored)))
    }
}

extension View {
    /// The theme chosen on this device, for the whole app.
    func appTheme() -> some View {
        modifier(AppTheme())
    }
}
