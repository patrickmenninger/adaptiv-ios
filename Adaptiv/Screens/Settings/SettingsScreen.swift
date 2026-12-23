import AdaptivKit
import SwiftUI

/// The web app's Settings page.
struct SettingsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = SettingsModel()
    @State private var isAskingToReload = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(SettingsText.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                ThemeControl()
                content
                // The sections under the form (weight, coach access) go here (T-153).
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .leaveGuard(isDirty: model.isDirty, isBusy: model.isSaving, title: "Discard your changes to your settings?")
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .alert("Discard your changes to your settings?", isPresented: $isAskingToReload) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard", role: .destructive) { reload() }
        } message: {
            Text("The latest settings replace what you changed here.")
        }
    }

    @ViewBuilder private var content: some View {
        if model.draft != nil {
            if let error = model.state.error {
                savedNotice(error)
            }
            SettingsFormView(model: model, save: save) {
                if model.isDirty { isAskingToReload = true } else { reload() }
            }
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    private func savedNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: "Showing saved settings. \(error.message)")
            if error.isRetryable {
                Button("Try again") { retry() }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, dependencies: dependencies, revision: changes.revision, force: force)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load(force: true) }.value
    }

    private func retry() {
        Task { await load(force: true) }
    }

    private func reload() {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task { await model.reload(userId: userId, dependencies: dependencies) }
    }

    private func save() {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Keyboard.hide()
        Task {
            await model.save(userId: userId, dependencies: dependencies, changes: changes)
            if let message = model.failure?.message ?? model.status {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }
}
