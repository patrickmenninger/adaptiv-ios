import AdaptivKit
import SwiftUI

/// Asks before a copy starts a new workout now.
struct CopyWorkoutSheet: View {
    let sessionId: UUID
    let text: String
    /// The new session runs.
    let started: (UUID) -> Void

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    @Environment(\.dismiss) private var dismiss
    @State private var writer = CopyWorkoutModel()

    init(sessionId: UUID, text: String, started: @escaping (UUID) -> Void) {
        self.sessionId = sessionId
        self.text = text
        self.started = started
    }

    var body: some View {
        SheetPage(
            title: FinishedActions.copyTitle, closeIdentifier: AccessibilityID.sheetCancel, isLocked: writer.isCopying
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text(text)
                    .font(.dm(16))
                    .foregroundStyle(Theme.foreground)
                if let failure = writer.failure {
                    NoticeView(tone: .error, text: failure)
                        .accessibilityIdentifier(AccessibilityID.sheetError)
                }
                button
            }
            .padding(.top, 14)
        }
        .tint(Theme.structureText)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(writer.isCopying)
    }

    private var button: some View {
        Button(writer.isCopying ? "Copying…" : "Copy workout") { copy() }
            .buttonStyle(.pill(.large))
            .disabled(writer.isCopying || writer.isUnsure)
            .accessibilityIdentifier(AccessibilityID.copyConfirm)
    }

    private func copy() {
        guard let dependencies = session.dependencies else { return }
        let running = activeSession.value?.session?.id
        Task {
            if let id = await writer.copy(
                sessionId, runningBefore: running, api: dependencies.api, logs: dependencies.logs,
                changes: changes)
            {
                started(id)
            } else if let failure = writer.failure {
                AccessibilityNotification.Announcement(failure).post()
            }
        }
    }
}
