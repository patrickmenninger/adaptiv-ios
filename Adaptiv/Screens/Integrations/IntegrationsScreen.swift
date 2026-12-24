import AdaptivKit
import SwiftUI

/// The Connections page: Garmin and MyNetDiary, each with its state, opening its page.
struct IntegrationsScreen: View {
    var body: some View {
        SettingsScaffold(title: "Connections") {
            IntegrationsData { _, page in
                row("Garmin", page.garmin.summary, page.garmin.status, .garmin)
                row(
                    IntegrationsText.myNetDiaryTitle, page.myNetDiary.summary, page.myNetDiary.status, .myNetDiary)
            }
        }
    }

    private func row(
        _ title: String, _ summary: String, _ status: IntegrationsPage.Status, _ page: SettingsPage
    ) -> some View {
        NavigationLink(value: AppRoute.settingsPage(page)) {
            SettingsLine(title: title) {
                SettingsValue(text: summary, color: status.tone == .bad ? Theme.danger : Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.moreRow(title.lowercased()))
    }
}

/// The integrations' state as a page shows it: loading, failed or the content. Nothing of it is saved.
struct IntegrationsData<Content: View>: View {
    @ViewBuilder let content: (IntegrationsViewData, IntegrationsPage) -> Content

    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @State var model = RemoteViewModel<IntegrationsViewData>()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let value = model.value {
                if let error = model.state.error {
                    SettingsStaleNotice(
                        text: "\(IntegrationsText.loadFailed) \(error.message)",
                        retry: error.isRetryable ? { retry() } : nil)
                }
                // Whether the server is backing off is decided now.
                content(value, IntegrationsPage(value, now: Date()))
            } else if let error = model.state.error {
                ErrorView(
                    title: IntegrationsText.loadFailed, message: error.message,
                    retry: error.isRetryable ? { retry() } : nil)
            } else {
                LoadingCards(count: 3)
            }
        }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, api: dependencies.api)
    }

    private func retry() {
        Task { await load() }
    }
}
