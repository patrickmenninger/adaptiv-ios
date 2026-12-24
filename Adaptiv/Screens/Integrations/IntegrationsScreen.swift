import AdaptivKit
import SwiftUI

/// The web app's Integrations page. Nothing of it is saved.
struct IntegrationsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(GarminModel.self) private var garmin
    @State private var model = RemoteViewModel<IntegrationsViewData>()
    @State private var keyDate = KeyDateDraft()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(IntegrationsText.subtitle)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(IntegrationsText.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .onChange(of: model.value, initial: true) { _, value in
            if let value { keyDate.receive(value.garmin.keyExpiresOn) }
        }
        // Not on the way out of a sync, which runs to its end.
        .onDisappear { garmin.clearMessages() }
    }

    @ViewBuilder private var content: some View {
        if let value = model.value {
            if let error = model.state.error {
                VStack(alignment: .leading, spacing: 4) {
                    NoticeView(tone: .warning, text: "\(IntegrationsText.loadFailed) \(error.message)")
                    if error.isRetryable {
                        Button("Try again") { retry() }
                            .font(.app(.subheadline, .medium))
                            .foregroundStyle(Theme.structureText)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier(AccessibilityID.errorRetry)
                    }
                }
            }
            cards(value)
        } else if let error = model.state.error {
            ErrorView(
                title: IntegrationsText.loadFailed, message: error.message,
                retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    @ViewBuilder private func cards(_ value: IntegrationsViewData) -> some View {
        // Whether the server is backing off is decided now, as the web app does.
        let page = IntegrationsPage(value, now: Date())
        GarminCard(
            garmin: page.garmin, today: value.today, model: garmin, keyDate: $keyDate, sync: sync, save: saveKey)
        MyNetDiaryCard(diary: page.myNetDiary)
        SyncRunsSection(runs: page.runs)
        MetricsSection(title: IntegrationsText.availableTitle, items: page.available, isMuted: false)
        MetricsSection(title: IntegrationsText.unavailableTitle, items: page.unavailable, isMuted: true)
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, api: dependencies.api)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }

    private func sync(retry: Bool) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        // Not the page's task: leaving must not cancel a sync.
        Task {
            announce(
                await garmin.sync(retry: retry, userId: userId, dependencies: dependencies, changes: changes))
        }
    }

    private func saveKey() {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        let date = keyDate.value
        Task {
            announce(await garmin.saveKey(date, userId: userId, dependencies: dependencies, changes: changes))
        }
    }

    private func announce(_ message: String?) {
        if let message { AccessibilityNotification.Announcement(message).post() }
    }
}
