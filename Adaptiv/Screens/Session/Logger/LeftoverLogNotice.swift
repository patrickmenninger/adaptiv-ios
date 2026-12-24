import AdaptivKit
import SwiftUI

/// Above a finished workout whose log is still on this device: after every finish, and when it was
/// finished elsewhere. A log the server holds all of is removed quietly; anything else stays until the
/// athlete removes it.
struct LeftoverLogNotice: View {
    let id: UUID

    // Not private: a private property would make the memberwise initializer private.
    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @State var message: String?
    @State var isAsking = false

    var body: some View {
        // A container that stays, so that the check is not restarted when the notice appears or goes.
        VStack(spacing: 0) { content }
            .task(id: changes.revision) { await check() }
            .alert("Delete the log on this phone?", isPresented: $isAsking) {
                Button("Delete", role: .destructive) { remove() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("What is stored only here is lost. This can't be undone.")
            }
    }

    @ViewBuilder private var content: some View {
        if let message {
            VStack(alignment: .leading, spacing: 4) {
                NoticeView(tone: .warning, text: message)
                    .accessibilityIdentifier(AccessibilityID.leftoverNotice)
                Button("Delete it from this phone") { isAsking = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.danger)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.leftoverRemove)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.bg)
        } else {
            // Something to hang the check on.
            Color.clear.frame(height: 0)
        }
    }

    private func check() async {
        guard let dependencies = session.dependencies,
            case .log(let log) = try? dependencies.logs.read(id), log.info != nil
        else {
            message = nil
            return
        }
        do {
            switch try await dependencies.api.read(ViewRequest<SessionViewData>.session(id)) {
            case .finishedStrength(let view):
                if LeftoverLog.isSaved(log, in: view) {
                    dependencies.logs.finished(id)
                    message = nil
                } else {
                    dependencies.logs.noteOver(id)
                    message = LeftoverLog.message(log)
                }
            case .live:
                message = nil
            case .finishedCardio(let view):
                if LeftoverLog.isSaved(log, in: view) {
                    dependencies.logs.finished(id)
                    message = nil
                } else {
                    dependencies.logs.noteOver(id)
                    message = LeftoverLog.message(log)
                }
            }
        } catch {
            // The log stays. The page itself says why it could not be loaded.
            if UserFacingError(error) != nil { message = LeftoverLog.unchecked }
        }
    }

    private func remove() {
        session.dependencies?.logs.finished(id)
        message = nil
    }
}
