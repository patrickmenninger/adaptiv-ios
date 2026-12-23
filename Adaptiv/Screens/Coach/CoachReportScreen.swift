import AdaptivKit
import SwiftUI

/// One weekly review with its full text. Only kept in memory.
struct CoachReportScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model: RemoteViewModel<CoachReportPage>

    init(id: UUID) {
        _model = State(
            initialValue: RemoteViewModel(fetch: { api in
                // Read into blocks here, once, and not on every redraw.
                try await CoachReportPage(api.read(ViewRequest<ReportViewData>.coachReport(id)))
            }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(CoachReportPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        Text(CoachReportPage.subtitle)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.muted)
        if let page = model.value {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            report(page)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    private func report(_ page: CoachReportPage) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            CoachReportSummary(title: CoachReportPage.heading, covers: page.covers, summary: page.summary)
            if !page.blocks.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    CoachHeading(CoachReportPage.fullReportTitle)
                    ReportMarkdownView(blocks: page.blocks)
                }
            }
            CoachRecommendationsView(recommendations: page.recommendations)
        }
        .textSelection(.enabled)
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
