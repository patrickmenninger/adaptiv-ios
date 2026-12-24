import SwiftUI

/// Asks before a form with unsaved changes is left. While there is something to lose, the system's
/// back button and its swipe are off and this one asks first. The screen also hides the tab bar, so
/// that no tab can be switched or popped away from under it.
private struct LeaveGuard: ViewModifier {
    let isDirty: Bool
    let isBusy: Bool
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var isAsking = false

    private var isGuarded: Bool { isDirty || isBusy }

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(isGuarded)
            .toolbar {
                if isGuarded {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            isAsking = true
                        } label: {
                            Image(systemName: "chevron.backward")
                                // As the system's own back button.
                                .foregroundStyle(Theme.foreground)
                                .accessibilityLabel("Back")
                        }
                        .disabled(isBusy)
                        .accessibilityIdentifier(AccessibilityID.builderBack)
                    }
                }
            }
            .alert(title, isPresented: $isAsking) {
                Button("Keep editing", role: .cancel) {}
                Button("Discard", role: .destructive) { dismiss() }
            } message: {
                Text("You have changes that are not saved. They will be lost if you leave.")
            }
    }
}

extension View {
    /// - Parameter isBusy: A save is running, so there is no leaving at all.
    func leaveGuard(
        isDirty: Bool, isBusy: Bool, title: String = "Discard your changes to this workout?"
    ) -> some View {
        modifier(LeaveGuard(isDirty: isDirty, isBusy: isBusy, title: title))
    }
}
