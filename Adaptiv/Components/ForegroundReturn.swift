import SwiftUI

/// Runs when the app comes back from the background. A system sheet or the control centre, which only
/// make the app inactive for a moment, do not count.
private struct ForegroundReturn: ViewModifier {
    let action: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @State private var wasInBackground = false

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase) { _, phase in
            if phase == .background {
                wasInBackground = true
            } else if phase == .active, wasInBackground {
                wasInBackground = false
                action()
            }
        }
    }
}

extension View {
    func onReturnToForeground(perform action: @escaping () -> Void) -> some View {
        modifier(ForegroundReturn(action: action))
    }
}
