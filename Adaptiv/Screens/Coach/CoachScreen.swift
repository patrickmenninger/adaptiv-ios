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
            VStack(alignment: .leading, spacing: 0) {
                PageTop()
                Text(CoachPage.title)
                    .font(.dm(28, .bold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 14)
                content
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollPosition($position)
        .refreshable { await refresh() }
        .screenBackground()
        .ownTop()
        .task(id: loadKey) { await load() }
        // Both: a page that is covered may see the change only once it is back.
        .onChange(of: navigator.coachNotice) { takeNotice() }
        .onAppear { takeNotice() }
    }

    @ViewBuilder private var content: some View {
        Text(CoachPage.subtitle)
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
            .padding(.top, 2)
        if let done {
            doneCard(done).padding(.top, 14)
        }
        if let shown = model.state.content {
            if let error = model.state.error {
                SettingsStaleNotice(
                    text: "Showing saved data. \(error.message)", retry: error.isRetryable ? { retry() } : nil)
            }
            CoachPageContent(page: CoachPage(shown.value))
                .padding(.top, 24)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards().padding(.top, 14)
        }
    }

    private func doneCard(_ done: CoachDoneNotice) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .info, text: done.text)
                .accessibilityIdentifier(AccessibilityID.coachDone)
            if let workout = done.workoutID {
                CoachLink(title: ProposalPage.viewWorkoutLink, route: .workout(workout))
                    .accessibilityIdentifier(AccessibilityID.coachDoneWorkout)
            }
        }
    }

    private func takeNotice() {
        if tab == nil { tab = navigator.tab }
        guard let left = navigator.coachNotice, left.tab == tab else { return }
        navigator.coachNotice = nil
        done = left.notice
        position.scrollTo(edge: .top)
        AccessibilityNotification.Announcement(left.notice.text).post()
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
        VStack(alignment: .leading, spacing: 28) {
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
        VStack(alignment: .leading, spacing: 0) {
            CoachHeading(CoachPage.pendingTitle)
            if page.pending.isEmpty {
                empty(CoachPage.noPendingText)
            }
            ForEach(page.pending) { row in
                CoachPendingCard(row: row)
            }
        }
    }

    @ViewBuilder private var latest: some View {
        if let latest = page.latest {
            VStack(alignment: .leading, spacing: 28) {
                CoachReportSummary(
                    title: CoachPage.latestTitle, covers: latest.covers, summary: latest.summary,
                    reportID: latest.reportID)
                CoachRecommendationsView(recommendations: latest.recommendations)
            }
            .textSelection(.enabled)
        } else {
            empty(CoachPage.noLatestText)
        }
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoachHeading(CoachPage.earlierTitle)
            CoachReviewRows(rows: page.earlier)
            if let cursor = page.olderCursor {
                CoachLink(title: CoachPage.olderLink, route: .coachReports(before: cursor))
                    .accessibilityIdentifier(AccessibilityID.coachOlderReviews)
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 0) {
            CoachHeading(CoachPage.historyTitle)
            if page.decided.isEmpty {
                empty(CoachPage.noHistoryText)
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
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .font(.dm(15))
            .foregroundStyle(Theme.muted)
            .padding(.top, 6)
    }
}
