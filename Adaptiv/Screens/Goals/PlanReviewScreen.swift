import AdaptivKit
import SwiftUI

/// The web app's review of a plan the coach proposed: what it holds, then accept, request changes or
/// reject. Kept in memory only.
struct PlanReviewScreen: View {
    let goalID: UUID
    let proposalID: UUID

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model: RemoteViewModel<PlanReviewViewData>
    /// Built once per answer: a long plan is too much to work out on every keystroke.
    @State private var page: PlanReviewPage?
    /// Nil until the first answer, which opens its first week.
    @State private var openWeeks: Set<CalendarDate>?
    @State private var choices = PlanReviewChoices()
    @State private var feedback = ""
    @State private var note = ""
    @State private var writer = PlanWriteModel()
    @State private var failure: Problem?
    /// Sent and on its way out.
    @State private var isSent = false
    @State private var isTyping = false

    private enum Action {
        case accept, changes, reject
    }

    /// What went wrong, shown where the button is.
    private struct Problem {
        let action: Action
        let message: String
    }

    init(goalID: UUID, proposalID: UUID) {
        self.goalID = goalID
        self.proposalID = proposalID
        _model = State(
            initialValue: RemoteViewModel(
                request: ViewRequest<PlanReviewViewData>.planReview(goalID: goalID, proposalID: proposalID)))
    }

    var body: some View {
        PlainPage(title: PlanReviewPage.title) {
            // Not a lazy stack: the page froze in one while it was scrolled.
            content.padding(.top, 4)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { acceptBar }
        .watchesKeyboard($isTyping)
        .refreshable { await refresh() }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .leaveGuard(isDirty: isDirty, isBusy: writer.running != nil, title: "Discard your answers?")
        .task(id: loadKey) { await load() }
        .onChange(of: model.value, initial: true) { show(model.value) }
    }

    private var isDirty: Bool {
        !isSent && page?.offersDecisions == true
            && (choices != PlanReviewChoices() || !feedback.isEmpty || !note.isEmpty)
    }

    private var isBusy: Bool { writer.running != nil || isSent }

    // MARK: - The page

    @ViewBuilder private var content: some View {
        if let page, let view = model.value {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            if let blocked = page.blockedText {
                NoticeView(tone: .error, text: blocked)
                    .accessibilityIdentifier(AccessibilityID.planReviewNotice)
            } else {
                plan(page, view: view)
            }
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    @ViewBuilder private func plan(_ page: PlanReviewPage, view: PlanReviewViewData) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(page.subtitle)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            if let notice = page.notice {
                NoticeView(tone: .info, text: notice)
                    .accessibilityIdentifier(AccessibilityID.planReviewNotice)
            }
            if let stale = page.staleText {
                NoticeView(tone: .error, text: stale)
                    .accessibilityIdentifier(AccessibilityID.planReviewStale)
            }
            // A plan that closed while something was being sent still says what happened.
            if !page.offersDecisions, let failure {
                errorNotice(failure.message)
            }
            PlanReviewIntro(page: page)
            if page.offersDecisions {
                decisions(page, view: view)
            } else {
                PlanReviewMilestones(page: page, bounds: nil, choices: $choices)
                weeks(page)
                if let note = page.decisionNote {
                    Text("Your note: \(note)")
                        .font(.dm(15))
                        .foregroundStyle(Theme.foreground)
                }
            }
        }
    }

    private func weeks(_ page: PlanReviewPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanReviewHeading(text: "Workouts (\(page.workoutCount))")
            PlanWeekList(
                weeks: page.weeks,
                expanded: Binding(get: { openWeeks ?? [] }, set: { openWeeks = $0 }))
        }
    }

    @ViewBuilder private func decisions(_ page: PlanReviewPage, view: PlanReviewViewData) -> some View {
        if let superseded = page.superseded {
            PlanReviewSuperseded(superseded: superseded)
        }
        PlanReviewMilestones(page: page, bounds: view.milestoneDates, choices: $choices)
            .disabled(isBusy)
        if !page.conflicts.isEmpty {
            PlanReviewConflicts(conflicts: page.conflicts, choices: $choices)
                .disabled(isBusy)
        }
        weeks(page)
        PlanReviewHeading(text: "Not quite right?")
        changesSection(preferred: page.staleText != nil)
        rejectSection
    }

    /// Accepting is what this page is for.
    @ViewBuilder private var acceptBar: some View {
        if let page, page.blockedText == nil, page.offersDecisions, !isTyping {
            BottomBar {
                if let failure, failure.action == .accept {
                    errorNotice(failure.message)
                }
                Button(isSending(.accept) ? "Applying…" : "Accept plan") { accept() }
                    .buttonStyle(.pill(.large))
                    .disabled(isBusy || !page.canAccept)
                    .accessibilityIdentifier(AccessibilityID.planReviewAccept)
            }
        }
    }

    private func changesSection(preferred: Bool) -> some View {
        let label = isSending(.changes) ? "Sending…" : "Request changes"
        return VStack(alignment: .leading, spacing: 10) {
            PlanReviewHeading(text: "Request changes")
            Text(PlanReviewPage.changesHint)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
            BuilderField(label: "What should change?") {
                TextField("", text: $feedback.limited(to: PlanReviewText.limit), axis: .vertical)
                    .lineLimit(2...10)
                    .builderInput()
                    .disabled(isBusy)
                    .accessibilityLabel("What should change?")
                    .accessibilityIdentifier(AccessibilityID.planFeedback)
            }
            if let failure, failure.action == .changes {
                errorNotice(failure.message)
            }
            Button(label) { requestChanges() }
                .buttonStyle(.pill(preferred ? .large : .largeQuiet))
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.planRequestChanges)
        }
    }

    private var rejectSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlanReviewHeading(text: "Reject plan")
            BuilderField(label: "Note (optional)") {
                TextField("", text: $note.limited(to: PlanReviewText.limit), axis: .vertical)
                    .lineLimit(1...8)
                    .builderInput()
                    .disabled(isBusy)
                    .accessibilityLabel("Note")
                    .accessibilityIdentifier(AccessibilityID.planNote)
            }
            if let failure, failure.action == .reject {
                errorNotice(failure.message)
            }
            SettingsLink(title: isSending(.reject) ? "Rejecting…" : "Reject plan", color: Theme.danger) { reject() }
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.planReject)
        }
    }

    private func errorNotice(_ text: String) -> some View {
        NoticeView(tone: .error, text: text)
            .accessibilityIdentifier(AccessibilityID.planReviewError)
    }

    // MARK: - Loading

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

    private func show(_ view: PlanReviewViewData?) {
        page = view.map(PlanReviewPage.init)
        if openWeeks == nil, let page { openWeeks = Set(page.weeks.prefix(1).map(\.id)) }
    }

    // MARK: - Sending

    private func isSending(_ action: Action) -> Bool {
        switch writer.running {
        case .accept?: action == .accept
        case .requestChanges?: action == .changes
        case .reject?: action == .reject
        default: false
        }
    }

    private func accept() {
        guard let view = model.value, page?.canAccept == true else { return }
        if let problem = choices.problem(for: view) {
            fail(.accept, problem)
            return
        }
        send(.accept(proposalID, choices.decisions(for: view)), from: .accept)
    }

    private func requestChanges() {
        guard let view = model.value else { return }
        if let problem = PlanReviewText.feedbackProblem(feedback) {
            fail(.changes, problem)
            return
        }
        send(
            .requestChanges(proposalID, previousRequest: view.request?.id, PlanReviewText.changesBody(feedback)),
            from: .changes)
    }

    private func reject() {
        if let problem = PlanReviewText.noteProblem(note) {
            fail(.reject, problem)
            return
        }
        send(.reject(proposalID, PlanReviewText.rejectBody(note)), from: .reject)
    }

    private func fail(_ action: Action, _ message: String) {
        failure = Problem(action: action, message: message)
        AccessibilityNotification.Announcement(message).post()
    }

    private func send(_ command: PlanCommand, from action: Action) {
        guard writer.running == nil, !isSent, case .signedIn(let userId, _) = session.state,
            let dependencies = session.dependencies
        else { return }
        Keyboard.hide()
        failure = nil
        Task {
            switch await writer.perform(
                command, goalID: goalID, userId: userId, dependencies: dependencies, changes: changes)
            {
            case .done(let notice):
                isSent = true
                navigator.goalNotice = notice
                navigator.showGoal(goalID, leaving: .planReview(goalID: goalID, proposalID: proposalID))
            case .failed(let problem):
                fail(action, ([problem.message] + problem.details).joined(separator: "\n"))
                // The plan may have closed or gone stale.
                await load()
            case .ignored:
                break
            }
        }
    }
}
