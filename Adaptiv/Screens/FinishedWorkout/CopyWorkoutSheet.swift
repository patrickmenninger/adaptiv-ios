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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(text)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.foreground)
                    if let failure = writer.failure {
                        NoticeView(tone: .error, text: failure)
                            .accessibilityIdentifier(AccessibilityID.sheetError)
                    }
                    button
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(FinishedActions.copyTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(writer.isCopying)
                        .accessibilityIdentifier(AccessibilityID.sheetCancel)
                }
            }
        }
        .tint(Theme.structureText)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(writer.isCopying)
    }

    private var button: some View {
        let isOff = writer.isCopying || writer.isUnsure
        return Button {
            copy()
        } label: {
            Text(writer.isCopying ? "Copying…" : "Copy workout")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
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
