import AdaptivKit
import SwiftUI

/// The web app's Weight page: the last month of MyNetDiary weigh-ins. Nothing of it is saved.
struct WeightScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = RemoteViewModel<WeightViewData>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(WeightText.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(WeightText.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        if let value = model.value {
            if let error = model.state.error {
                VStack(alignment: .leading, spacing: 4) {
                    NoticeView(tone: .warning, text: "\(WeightText.loadFailed) \(error.message)")
                    if error.isRetryable {
                        Button("Try again") { retry() }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.structureText)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier(AccessibilityID.errorRetry)
                    }
                }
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
            latestCard(latest)
            RecoveryTrendChart(trend: month.chart)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            recent(month.recent)
        } else {
            EmptyCard(title: WeightText.emptyTitle, hint: WeightText.emptyHint)
        }
        Text(month.updated)
            .font(.caption)
            .foregroundStyle(Theme.muted)
            .accessibilityIdentifier(AccessibilityID.weightUpdated)
    }

    private func latestCard(_ latest: WeightMonth.Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(WeightText.latestCaption)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(latest.display)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Theme.foreground)
            Text(latest.longDate)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.weightLatest)
    }

    private func recent(_ entries: [WeightMonth.Entry]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(WeightText.recentTitle)
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(entries) { entry in
                    HStack {
                        Text(entry.shortDate)
                        Spacer()
                        Text(entry.display)
                            .fontWeight(.medium)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
                    .frame(minHeight: 48)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16)
            .card()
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
