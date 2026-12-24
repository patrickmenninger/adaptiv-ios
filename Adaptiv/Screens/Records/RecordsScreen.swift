import AdaptivKit
import SwiftUI

/// Every current record: the web app's `records` page. Holds Garmin values, so kept in memory only.
struct RecordsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = RemoteViewModel<RecordsViewData>(request: .records)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(RecordsContent.subtitle)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Records")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        let state = model.state
        if let view = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            records(RecordsContent(view))
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func records(_ content: RecordsContent) -> some View {
        if content.isEmpty {
            EmptyCard(title: RecordsContent.emptyTitle, hint: RecordsContent.emptyHint)
            if let since = content.since { note(since) }
        } else {
            if let since = content.since { note(since) }
            ForEach(content.cardio) { group in
                VStack(alignment: .leading, spacing: 4) {
                    SectionHeading(title: group.title) { EmptyView() }
                    RecordLineList(lines: group.lines, group: group.id)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionHeading(title: "Strength") { EmptyView() }
                if content.strength.isEmpty {
                    note(RecordsContent.noStrength)
                }
                ForEach(content.strength) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.name)
                            .font(.app(.footnote, .bold))
                            .foregroundStyle(Theme.muted)
                            .accessibilityAddTraits(.isHeader)
                        RowDivider()
                        RecordLineList(lines: group.lines, group: group.id.uuidString.lowercased())
                    }
                    .padding(.top, 8)
                }
            }
            note(content.closing)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.app(.footnote))
            .foregroundStyle(Theme.muted)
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
