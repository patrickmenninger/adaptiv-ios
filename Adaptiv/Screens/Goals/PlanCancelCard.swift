import AdaptivKit
import SwiftUI

/// The card of the popup that cancels a plan: what that does, a reason, and the two answers.
struct PlanCancelCard: View {
    let warning: String
    /// Returns what went wrong, or nil once the plan is cancelled.
    let send: @MainActor (String) async -> String?

    // Not private, or the memberwise initializer would be.
    @Environment(\.closePopup) var closePopup
    @State var reason = ""
    @State var failure: String?
    @State var isSending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(warning)
                .font(.dm(15))
                .foregroundStyle(Theme.foreground)
            reasonField
            if let failure {
                NoticeView(tone: .error, text: failure)
                    .accessibilityIdentifier(AccessibilityID.planCancelError)
            }
            VStack(spacing: 4) {
                Button("Keep plan") { closePopup() }
                    .buttonStyle(.pill(.large))
                    .disabled(isSending)
                    .locksPopup(isSending)
                    .accessibilityIdentifier(AccessibilityID.planCancelKeep)
                Button(isSending ? "Cancelling…" : "Cancel plan", role: .destructive) { confirm() }
                    .font(.dm(16, .semibold))
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .disabled(isSending)
                    .accessibilityIdentifier(AccessibilityID.planCancelConfirm)
            }
        }
    }

    private var reasonField: some View {
        BuilderField(label: "Reason (optional)") {
            TextField("", text: $reason.limited(to: PlanCancelReason.limit), axis: .vertical)
                .lineLimit(1...4)
                .builderInput()
                .disabled(isSending)
                .accessibilityLabel("Reason")
                .accessibilityIdentifier(AccessibilityID.planCancelReason)
            Text("\(reason.utf16.count)/\(PlanCancelReason.limit)")
                .font(.dm(13))
                .foregroundStyle(Theme.muted)
        }
    }

    private func confirm() {
        guard !isSending else { return }
        Keyboard.hide()
        failure = nil
        isSending = true
        Task {
            if let problem = await send(reason) {
                failure = problem
                AccessibilityNotification.Announcement(problem).post()
                isSending = false
            } else {
                closePopup()
            }
        }
    }
}
