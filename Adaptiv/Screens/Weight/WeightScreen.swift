import AdaptivKit
import SwiftUI

/// The web app's Weight page: the last month of MyNetDiary weigh-ins. Nothing of it is saved.
struct WeightScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = RemoteViewModel<WeightViewData>()

    var body: some View {
        SettingsScaffold(title: WeightText.title) {
            Text(WeightText.subtitle)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 14)
            content
        }
        .refreshable { await refresh() }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        if let value = model.value {
            if let error = model.state.error {
                SettingsStaleNotice(
                    text: "\(WeightText.loadFailed) \(error.message)",
                    retry: error.isRetryable ? { retry() } : nil)
            }
            month(WeightMonth(value))
        } else if let error = model.state.error {
            ErrorView(
                title: WeightText.loadFailed, message: error.message,
                retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 3)
        }
    }

    @ViewBuilder private func month(_ month: WeightMonth) -> some View {
        if let latest = month.latest {
            latestWeight(latest)
            RecoveryTrendChart(trend: month.chart)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            recent(month.recent)
        } else {
            Text(WeightText.emptyTitle)
                .font(.dm(18, .bold))
                .foregroundStyle(Theme.foreground)
            SettingsNote(text: WeightText.emptyHint)
        }
        SettingsNote(text: month.updated)
            .accessibilityIdentifier(AccessibilityID.weightUpdated)
    }

    private func latestWeight(_ latest: WeightMonth.Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(WeightText.latestCaption)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            Text(latest.display)
                .font(.dm(40, .light))
                .foregroundStyle(Theme.foreground)
            Text(latest.longDate)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.weightLatest)
    }

    @ViewBuilder private func recent(_ entries: [WeightMonth.Entry]) -> some View {
        SectionTitle(title: WeightText.recentTitle)
        ForEach(entries) { entry in
            SettingsLine(title: entry.shortDate, height: 48) {
                Text(entry.display)
                    .font(.dm(17))
                    .foregroundStyle(Theme.foreground)
            }
            .accessibilityElement(children: .combine)
        }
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
}
