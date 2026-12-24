import AdaptivKit
import SwiftUI

/// The bottom of the logger: "Finish Workout" and, once tapped, the web app's question with End early and
/// Discard.
struct LoggerFinishPanel: View {
    enum Step {
        case confirm, endEarly
    }

    @Binding var step: Step?
    let failure: String?
    let isSending: Bool
    let isDiscarding: Bool
    let finish: () -> Void
    let endEarly: (String) -> Void
    let discard: () -> Void
    /// The question before the finish.
    var prompt = LoggerText.finishPrompt

    // Not private: a private property would make the memberwise initializer private.
    @State var reason = ""
    @State var reasonError: String?

    private var isBusy: Bool { isSending || isDiscarding }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Above the buttons, so that it is seen where the tap was.
            if let failure {
                NoticeView(tone: .error, text: failure)
                    .accessibilityIdentifier(AccessibilityID.sessionError)
            }
            switch step {
            case .confirm: confirmation
            case .endEarly: reasonForm
            case nil:
                primary(isSending ? "Finishing…" : "Finish Workout", AccessibilityID.loggerFinish) {
                    Keyboard.hide()
                    step = .confirm
                }
            }
        }
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(prompt)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
            primary(isSending ? "Finishing…" : "Confirm finish", AccessibilityID.loggerConfirmFinish, action: finish)
            secondary("Keep going", AccessibilityID.loggerKeepGoing) { step = nil }
            secondary("End early (incomplete)", AccessibilityID.loggerEndEarly) { step = .endEarly }
            secondary(
                isDiscarding ? "Discarding…" : "Discard workout", AccessibilityID.sessionDiscard,
                color: Theme.danger, action: discard)
        }
        .padding(14)
        .card()
    }

    private var reasonForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Why are you ending early?")
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            TextField("", text: $reason.limited(to: DeviationRules.maxReason))
                .builderInput()
                .accessibilityLabel("Why are you ending early?")
                .accessibilityIdentifier(AccessibilityID.loggerReason)
                .onChange(of: reason) { reasonError = nil }
            if let reasonError {
                Text(reasonError)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.danger)
            }
            primary(isSending ? "Finishing…" : "End as incomplete", AccessibilityID.loggerEndConfirm) {
                do throws(DeviationRules.ReasonProblem) {
                    let text = try DeviationRules.requiredReason(reason)
                    reasonError = nil
                    endEarly(text)
                } catch {
                    reasonError = error.message
                }
            }
            secondary("Cancel", AccessibilityID.loggerKeepGoing) {
                reasonError = nil
                step = nil
            }
        }
        .padding(14)
        .card()
    }

    private func primary(_ text: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .opacity(isBusy ? 0.5 : 1)
        .accessibilityIdentifier(id)
    }

    private func secondary(
        _ text: String, _ id: String, color: Color = Theme.foreground, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(text)
                .fontWeight(.semibold)
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityIdentifier(id)
    }
}
