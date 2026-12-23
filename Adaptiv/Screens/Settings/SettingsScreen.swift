import AdaptivKit
import SwiftUI

/// The web app's Settings page.
struct SettingsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = SettingsModel()
    /// Holds a new coach token, in memory only.
    @State private var tokens = CoachTokensModel()
    @State private var isAskingToReload = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(SettingsText.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                ThemeControl()
                content
                sections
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
        .leaveGuard(
            isDirty: model.isDirty, isBusy: model.isSaving || tokens.isCreating,
            title: "Discard your changes to your settings?")
        // A token is shown only while this page is.
        .onDisappear { tokens.dismissToken() }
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

    /// What the web app's Settings has under its form, in its order.
    @ViewBuilder private var sections: some View {
        if model.draft != nil, let view = model.state.content?.value {
            weightRow(view)
            coachSwitch(.weeklyReview)
            coachSwitch(.nutrition)
            coachSwitch(.autoApply)
            WeighInReminderSection()
            CoachTokensSection(
                tokens: view.tokens, offered: offered(view), model: tokens, isBusy: model.isBusy,
                create: { create(offered(view)) }, revoke: revoke)
        }
    }

    private func weightRow(_ view: SettingsViewData) -> some View {
        NavigationLink(value: AppRoute.weight) {
            ListRow(symbol: "scalemass", color: Theme.structureText, title: WeightText.title) {
                Text(WeightText.rowMeta(view.weight, unit: view.profile.weightUnit))
            }
        }
        .buttonStyle(.plain)
        .card()
        // Leaving would lose the token that is on its way.
        .disabled(tokens.isCreating)
        .accessibilityIdentifier(AccessibilityID.settingsWeight)
    }

    private func coachSwitch(_ kind: CoachSwitchKind) -> some View {
        CoachSwitchSection(kind: kind, model: model) { setSwitch(kind, $0) }
    }

    /// The scopes of the server that this build knows.
    private func offered(_ view: SettingsViewData) -> [CoachScope] {
        view.coachScopes.compactMap(\.value)
    }

    private func setSwitch(_ kind: CoachSwitchKind, _ on: Bool) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            let message = await model.setSwitch(
                kind, on: on, userId: userId, dependencies: dependencies, changes: changes)
            announce(message)
        }
    }

    private func create(_ offered: [CoachScope]) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Keyboard.hide()
        Task {
            let message = await tokens.create(
                offered: offered, userId: userId, dependencies: dependencies, settings: model)
            announce(message)
        }
    }

    private func revoke(_ id: UUID) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            let message = await tokens.revoke(id, userId: userId, dependencies: dependencies, settings: model)
            announce(message)
        }
    }

    private func announce(_ message: String?) {
        if let message { AccessibilityNotification.Announcement(message).post() }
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
        tokens.follow(userId: userId)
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
