import AdaptivKit
import SwiftUI

/// The web app's Coach page: why reviews are paused, proposed changes, the latest review, earlier
/// ones and what was decided.
struct CoachScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(CoachModel.self) private var model
    @Environment(AppNavigator.self) private var navigator
    /// What a decision left to say.
    @State private var done: CoachDoneNotice?
    /// The tab this page is on; another tab may hold a Coach page too.
    @State private var tab: AppTab?
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .scrollPosition($position)
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(CoachPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        // Both: a page that is covered may see the change only once it is back.
        .onChange(of: navigator.coachNotice) { takeNotice() }
        .onAppear { takeNotice() }
    }

    @ViewBuilder private var content: some View {
        Text(CoachPage.subtitle)
            .font(.app(.footnote, .semibold))
            .foregroundStyle(Theme.muted)
        if let done {
            doneCard(done)
        }
        if let shown = model.state.content {
            if let error = model.state.error {
                savedNotice(error)
            }
            CoachPageContent(page: CoachPage(shown.value))
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    private func doneCard(_ done: CoachDoneNotice) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(done.text)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
                .accessibilityIdentifier(AccessibilityID.coachDone)
            if let workout = done.workoutID {
                CoachLink(title: ProposalPage.viewWorkoutLink, route: .workout(workout))
                    .accessibilityIdentifier(AccessibilityID.coachDoneWorkout)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func takeNotice() {
        if tab == nil { tab = navigator.tab }
        guard let left = navigator.coachNotice, left.tab == tab else { return }
        navigator.coachNotice = nil
        done = left.notice
        position.scrollTo(edge: .top)
        AccessibilityNotification.Announcement(left.notice.text).post()
    }

    private func savedNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: "Showing saved data. \(error.message)")
            if error.isRetryable {
                Button("Try again", action: retry)
                    .font(.app(.subheadline, .medium))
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
        Task { await refresh() }
    }
}

private struct CoachPageContent: View {
    let page: CoachPage

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let status = page.status {
                CoachStatusCard(status: status)
            }
            pending
            latest
            if !page.earlier.isEmpty {
                earlier
            }
            history
            footer
        }
    }

    private var pending: some View {
        VStack(alignment: .leading, spacing: 10) {
            CoachHeading(CoachPage.pendingTitle)
            if page.pending.isEmpty {
                Text(CoachPage.noPendingText)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            }
            ForEach(page.pending) { row in
                CoachPendingCard(row: row)
            }
        }
    }

    @ViewBuilder private var latest: some View {
        if let latest = page.latest {
            VStack(alignment: .leading, spacing: 16) {
                CoachReportSummary(
                    title: CoachPage.latestTitle, covers: latest.covers, summary: latest.summary,
                    reportID: latest.reportID)
                CoachRecommendationsView(recommendations: latest.recommendations)
            }
            .textSelection(.enabled)
        } else {
            Text(CoachPage.noLatestText)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        }
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: 10) {
            CoachHeading(CoachPage.earlierTitle)
            VStack(spacing: 0) {
                CoachReviewRows(rows: page.earlier)
            }
            .card()
            if let cursor = page.olderCursor {
                CoachLink(title: CoachPage.olderLink, route: .coachReports(before: cursor))
                    .accessibilityIdentifier(AccessibilityID.coachOlderReviews)
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 10) {
            CoachHeading(CoachPage.historyTitle)
            if page.decided.isEmpty {
                Text(CoachPage.noHistoryText)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(page.decided) { row in
                CoachDecidedCard(row: row)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoachLink(title: CoachPage.memoryLink, route: .coachMemory)
                .accessibilityIdentifier(AccessibilityID.coachMemoryLink)
            Text(CoachPage.footnote)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
    }
}
