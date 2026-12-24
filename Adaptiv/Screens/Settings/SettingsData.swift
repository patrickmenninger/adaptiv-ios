import AdaptivKit
import Observation
import SwiftUI

/// The settings as a page shows them: loading, failed or the content. The model is the tab's, so that all
/// pages see one draft and one save at a time.
struct SettingsData<Content: View>: View {
    @ViewBuilder let content: (SettingsViewData) -> Content

    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @Environment(SettingsModel.self) var model

    var body: some View {
        // A real container, not a `Group`: the load task must not restart when the content changes.
        VStack(alignment: .leading, spacing: 0) {
            if model.draft != nil, let view = model.state.content?.value {
                if let error = model.state.error {
                    SettingsStaleNotice(
                        text: "Showing saved settings. \(error.message)",
                        retry: error.isRetryable ? { retry() } : nil)
                }
                content(view)
            } else if let error = model.state.error {
                ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
            } else {
                LoadingCards(count: 4)
            }
        }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, dependencies: dependencies, revision: changes.revision, force: force)
    }

    private func retry() {
        Task { await load(force: true) }
    }
}

private struct SettingsRefresh: ViewModifier {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(SettingsModel.self) private var model

    func body(content: Content) -> some View {
        content.refreshable {
            guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
                return
            }
            // Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
            await Task {
                await model.load(
                    userId: userId, dependencies: dependencies, revision: changes.revision, force: true)
            }.value
        }
    }
}

extension View {
    func refreshesSettings() -> some View { modifier(SettingsRefresh()) }
}

/// What one page has to say about its changes, and the text being typed in its popup. A popup reads it, so
/// that nothing typed is lost when its card is laid out again.
@MainActor
@Observable
final class SettingsEdit {
    var text = ""
    private(set) var failure: SettingsModel.Failure?
    private(set) var isSaved = false

    func begin(_ text: String = "") {
        self.text = text
        failure = nil
        isSaved = false
    }

    /// Saves one change. False if it was not saved.
    @discardableResult
    func save(
        _ field: SettingsField, model: SettingsModel, session: SessionModel, changes: DataChanges,
        _ edit: (inout SettingsFields) -> Void
    ) async -> Bool {
        guard !model.isBusy, case .signedIn(let userId, _) = session.state,
            let dependencies = session.dependencies
        else { return false }
        failure = nil
        isSaved = false
        let result = await model.save(
            field, userId: userId, dependencies: dependencies, changes: changes, edit)
        failure = result
        isSaved = result == nil
        AccessibilityNotification.Announcement(result?.message ?? SettingsText.saved).post()
        return result == nil
    }

    func reload(model: SettingsModel, session: SessionModel) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        failure = await model.reload(userId: userId, dependencies: dependencies)
    }
}

/// What the last change came to.
struct SettingsMessages: View {
    let edit: SettingsEdit
    var showsSaved = true

    @Environment(SessionModel.self) var session
    @Environment(SettingsModel.self) var model

    var body: some View {
        if let failure = edit.failure {
            VStack(alignment: .leading, spacing: 4) {
                NoticeView(
                    tone: .error,
                    text: ([failure.message] + failure.details.map { "• \($0)" }).joined(separator: "\n")
                )
                .accessibilityIdentifier(AccessibilityID.settingsError)
                if failure.canReload {
                    SettingsLink(title: "Reload") {
                        Task { await edit.reload(model: model, session: session) }
                    }
                    .disabled(model.isBusy)
                    .accessibilityIdentifier(AccessibilityID.settingsReload)
                }
            }
            .padding(.top, 14)
        } else if showsSaved && edit.isSaved {
            SettingsNote(text: SettingsText.saved)
                .accessibilityIdentifier(AccessibilityID.settingsStatus)
        }
    }
}
