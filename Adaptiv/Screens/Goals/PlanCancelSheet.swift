import AdaptivKit
import SwiftUI

/// Says what cancelling the plan does, asks for a reason and cancels it.
struct PlanCancelSheet: View {
    let warning: String
    /// Returns what went wrong, or nil once the plan is cancelled.
    let send: @MainActor (String) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var failure: String?
    @State private var isSending = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Not in the bar, where it does not fit between the buttons.
                    Text("Cancel this plan?")
                        .font(.app(.headline))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Text(warning)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.foreground)
                    reasonField
                    if let failure {
                        NoticeView(tone: .error, text: failure)
                            .accessibilityIdentifier(AccessibilityID.planCancelError)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Keep plan") { dismiss() }
                        .disabled(isSending)
                        .accessibilityIdentifier(AccessibilityID.planCancelKeep)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSending ? "Cancelling…" : "Cancel plan", role: .destructive) { confirm() }
                        .disabled(isSending)
                        .accessibilityIdentifier(AccessibilityID.planCancelConfirm)
                }
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isSending)
    }

    private var reasonField: some View {
        BuilderField(label: "Reason (optional)") {
            TextField("", text: $reason.limited(to: PlanCancelReason.limit), axis: .vertical)
                .lineLimit(3...8)
                .builderInput()
                .disabled(isSending)
                .accessibilityLabel("Reason")
                .accessibilityIdentifier(AccessibilityID.planCancelReason)
            Text("\(reason.utf16.count)/\(PlanCancelReason.limit)")
                .font(.app(.caption))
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
                dismiss()
            }
        }
    }
}
