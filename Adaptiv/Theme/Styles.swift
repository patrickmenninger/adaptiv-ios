import SwiftUI

extension View {
    /// The page background behind a screen's content.
    func screenBackground() -> some View {
        background(Theme.bg.ignoresSafeArea())
    }
}
