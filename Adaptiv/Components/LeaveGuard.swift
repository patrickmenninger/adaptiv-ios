import SwiftUI

/// What the back button of `PageTop` does where leaving is not free.
struct LeavePage {
    let action: @MainActor () -> Void
}

extension EnvironmentValues {
    @Entry var leavePage: LeavePage?
}

/// Asks before a form with unsaved changes is left. While there is something to lose, the back button and
/// its swipe are off and this one asks first. The screen also hides the tab bar, so that no tab can be
/// switched or popped away from under it.
private struct LeaveGuard: ViewModifier {
    let isDirty: Bool
    let isBusy: Bool
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var isAsking = false
    @State private var isLeaving = false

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
            .environment(
                \.leavePage,
                isGuarded
                    ? LeavePage {
                        Keyboard.hide()
                        if !isBusy { isAsking = true }
                    } : nil
            )
            .onChange(of: isGuarded, initial: true) { SwipeBack.isBlocked = isGuarded }
            .onDisappear { SwipeBack.isBlocked = false }
            .popup(isPresented: $isAsking, title: title, subtitle: "Your changes are not saved.") {
                LeaveQuestion { isLeaving = true }
            }
            // Once the question is gone: a page does not leave from under it.
            .onChange(of: isAsking) { if !isAsking, isLeaving { dismiss() } }
    }
}

private struct LeaveQuestion: View {
    let discard: () -> Void
    @Environment(\.closePopup) private var closePopup

    init(discard: @escaping () -> Void) {
        self.discard = discard
    }

    var body: some View {
        VStack(spacing: 4) {
            Button("Keep editing") { closePopup() }
                .buttonStyle(.pill(.large))
                .accessibilityIdentifier("leave.keep")
            Button("Discard") {
                discard()
                closePopup()
            }
            .font(.dm(16, .semibold))
            .foregroundStyle(Theme.danger)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
            .accessibilityIdentifier("leave.discard")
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
