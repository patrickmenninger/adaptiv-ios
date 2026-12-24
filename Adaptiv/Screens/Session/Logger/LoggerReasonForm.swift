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
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.foreground)
            TextField("", text: $edits.reason.limited(to: DeviationRules.maxReason))
                .builderInput()
                .accessibilityLabel(question)
                .accessibilityIdentifier(AccessibilityID.loggerFormReason)
            if let error = edits.formError {
                Text(error)
                    .font(.dm(14))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.loggerFormError)
            }
            HStack(spacing: 8) {
                Button(confirmLabel) { edits.submitForm() }
                    .buttonStyle(.pill())
                    .accessibilityIdentifier(AccessibilityID.loggerFormConfirm)
                LoggerQuietButton(text: "Cancel", action: { edits.cancelForm() })
                    .accessibilityIdentifier(AccessibilityID.loggerFormCancel)
            }
        }
        .padding(12)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .id(Self.anchor)
    }
}

/// A blue word of the logger's forms and lists, or a red one.
struct LoggerQuietButton: View {
    let text: String
    var color: Color = Theme.structureText
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.dm(15, .semibold))
                .foregroundStyle(color)
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
