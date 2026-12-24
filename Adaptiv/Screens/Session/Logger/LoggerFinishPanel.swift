import AdaptivKit
import SwiftUI

/// The question after "Finish", in the middle of the screen: finish, end early with a reason, or discard.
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
    @Environment(\.closePopup) var closePopup

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let failure {
                NoticeView(tone: .error, text: failure).accessibilityIdentifier(AccessibilityID.sessionError)
            }
            if step == .endEarly { reasonForm } else { confirmation }
        }
        .disabled(isSending || isDiscarding)
        .locksPopup(isSending)
    }

    @ViewBuilder private var confirmation: some View {
        // The title asks already.
        let rest = prompt.replacingOccurrences(of: "Finish this workout?", with: "").trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { Text(rest).font(.dm(15)).foregroundStyle(Theme.muted) }
        Button(isSending ? "Finishing…" : "Finish workout", action: finish)
            .buttonStyle(.pill(.large))
            .accessibilityIdentifier(AccessibilityID.loggerConfirmFinish)
        VStack(spacing: 0) {
            words("Keep going", AccessibilityID.loggerKeepGoing) { closePopup() }
            words("End early", AccessibilityID.loggerEndEarly) { step = .endEarly }
            words(
                isDiscarding ? "Discarding…" : "Discard workout", AccessibilityID.sessionDiscard, color: Theme.danger
            ) {
                closePopup()
                // The next question opens once this one is gone.
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    discard()
                }
            }
        }
    }

    @ViewBuilder private var reasonForm: some View {
        TextField(text: $reason.limited(to: DeviationRules.maxReason), axis: .vertical) {
            Text("Why are you ending early?").foregroundStyle(Theme.muted)
        }
        .font(.dm(16))
        .lineLimit(1...4)
        .padding(14)
        .background(Theme.soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityLabel("Why are you ending early?")
        .accessibilityIdentifier(AccessibilityID.loggerReason)
        .onChange(of: reason) { reasonError = nil }
        if let reasonError {
            Text(reasonError).font(.dm(14)).foregroundStyle(Theme.danger)
        }
        Button(isSending ? "Finishing…" : "End workout") {
            do throws(DeviationRules.ReasonProblem) {
                let text = try DeviationRules.requiredReason(reason)
                reasonError = nil
                endEarly(text)
            } catch {
                reasonError = error.message
            }
        }
        .buttonStyle(.pill(.large))
        .accessibilityIdentifier(AccessibilityID.loggerEndConfirm)
        words("Back", AccessibilityID.loggerKeepGoing) {
            reasonError = nil
            step = .confirm
        }
    }

    private func words(
        _ text: String, _ id: String, color: Color = Theme.foreground, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(text)
                .font(.dm(16, .semibold))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

extension View {
    /// The question after "Finish", open while `step` is set.
    func finishPopup(step: Binding<LoggerFinishPanel.Step?>, panel: @escaping () -> LoggerFinishPanel) -> some View {
        popup(
            isPresented: Binding(get: { step.wrappedValue != nil }, set: { if !$0 { step.wrappedValue = nil } }),
            title: step.wrappedValue == .endEarly ? "End early?" : "Finish workout?"
        ) { panel() }
    }
}
