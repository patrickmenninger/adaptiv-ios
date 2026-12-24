import AdaptivKit
import SwiftUI

/// The web app's Recovery page: last night, today's values and trends over 7, 30 or 90 days.
struct RecoveryScreen: View {
    private struct Key: Hashable {
        let userId: String
        let revision: Int
        let range: RecoveryRange
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model = RecoveryModel()

    var body: some View {
        PlainPage(title: RecoveryPage.title, subtitle: page?.subtitle ?? RecoveryPage.noNight) {
            content
        }
        .refreshable { await refresh() }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    private var page: RecoveryPage? { model.state.content.map { RecoveryPage($0.value) } }

    @ViewBuilder private var content: some View {
        let shown = model.state.content
        ranges
        if let shown, let page {
            if let error = model.state.error {
                SettingsStaleNotice(
                    text: "Showing saved data. \(error.message)", retry: error.isRetryable ? { retry() } : nil)
            }
            answer(page, days: shown.value.range)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    private var ranges: some View {
        FilterPills(
            options: RecoveryRange.allCases.map { (value: $0, title: RecoveryText.rangeLabel($0)) },
            selection: Binding(get: { model.state.range }, set: { model.select($0) })
        )
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    @ViewBuilder private func answer(_ page: RecoveryPage, days: Int) -> some View {
        // The previous range's numbers, with their own dates, until the chosen one answers.
        let isPrevious = days != model.state.range.rawValue
        if isPrevious {
            Text("Still showing \(days) days while \(model.state.range.rawValue) days load.")
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
        if page.isEmpty {
            EmptyCard(title: RecoveryPage.emptyTitle, hint: RecoveryPage.emptyHint)
            Button("Go to Integrations") { navigator.open(.integrations) }
                .buttonStyle(.pill(.large))
        } else {
            RecoveryContent(page: page, load: model.trainingLoad(days: days))
                .opacity(isPrevious ? 0.5 : 1)
                // A new range starts without a picked day.
                .id(days)
        }
    }

    private var loadKey: Key? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return Key(userId: userId, revision: changes.revision, range: model.state.range)
    }

    private func load(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, dependencies: dependencies, force: force)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load(force: true) }.value
    }

    private func retry() {
        Task { await refresh() }
    }
}
