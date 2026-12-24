import AdaptivKit
import SwiftUI

/// The web app's inline "reason + Confirm / Cancel". One is open at a time.
struct LoggerReasonForm: View {
    /// Where the screen scrolls to, so that the form is not left behind the tab bar.
    static let anchor = "logger.reasonForm"

    @Bindable var edits: LoggerEdits
    let question: String
    let confirmLabel: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            TextField("", text: $edits.reason.limited(to: DeviationRules.maxReason))
                .builderInput()
                .accessibilityLabel(question)
                .accessibilityIdentifier(AccessibilityID.loggerFormReason)
            if let error = edits.formError {
                Text(error)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.loggerFormError)
            }
            HStack(spacing: 8) {
                Button {
                    edits.submitForm()
                } label: {
                    Text(confirmLabel)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.primary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.loggerFormConfirm)
                LoggerQuietButton(text: "Cancel", action: { edits.cancelForm() })
                    .accessibilityIdentifier(AccessibilityID.loggerFormCancel)
            }
        }
        .padding(12)
        .background(Theme.cell.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .id(Self.anchor)
    }
}

/// An outlined button of the logger's cards.
struct LoggerQuietButton: View {
    let text: String
    var color: Color = Theme.foreground
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.app(.subheadline, .semibold))
                .foregroundStyle(color)
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
