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
        ScrollView {
            // Only the weeks are lazy: with the milestones' date pickers in a lazy stack the page hung
            // once they scrolled away.
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle(PlanReviewPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .toolbar(.hidden, for: .tabBar)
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
        Text(page.subtitle)
            .font(.subheadline)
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
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
            }
        }
    }

    @ViewBuilder private func weeks(_ page: PlanReviewPage) -> some View {
        PlanReviewHeading(text: "Workouts (\(page.workoutCount))")
        LazyVStack(alignment: .leading, spacing: 16) {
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
        if let failure, failure.action == .accept {
            errorNotice(failure.message)
        }
        primaryButton(
            isSending(.accept) ? "Applying…" : "Accept plan", id: AccessibilityID.planReviewAccept,
            isOff: isBusy || !page.canAccept
        ) { accept() }
        if let stale = page.staleText {
            Text(stale)
                .font(.subheadline)
                .foregroundStyle(Theme.danger)
        }
        PlanReviewHeading(text: "Not quite right?")
        changesCard(preferred: page.staleText != nil)
        rejectCard
    }

    private func changesCard(preferred: Bool) -> some View {
        let label = isSending(.changes) ? "Sending…" : "Request changes"
        return VStack(alignment: .leading, spacing: 10) {
            Text("Request changes")
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(PlanReviewPage.changesHint)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            BuilderField(label: "What should change?") {
                TextField("", text: $feedback.limited(to: PlanReviewText.limit), axis: .vertical)
                    .lineLimit(3...10)
                    .builderInput()
                    .disabled(isBusy)
                    .accessibilityLabel("What should change?")
                    .accessibilityIdentifier(AccessibilityID.planFeedback)
            }
            if let failure, failure.action == .changes {
                errorNotice(failure.message)
            }
            if preferred {
                primaryButton(label, id: AccessibilityID.planRequestChanges, isOff: isBusy) { requestChanges() }
            } else {
                Button(label) { requestChanges() }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.planRequestChanges)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var rejectCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reject plan")
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            BuilderField(label: "Note (optional)") {
                TextField("", text: $note.limited(to: PlanReviewText.limit), axis: .vertical)
                    .lineLimit(2...8)
                    .builderInput()
                    .disabled(isBusy)
                    .accessibilityLabel("Note")
                    .accessibilityIdentifier(AccessibilityID.planNote)
            }
            if let failure, failure.action == .reject {
                errorNotice(failure.message)
            }
            Button(isSending(.reject) ? "Rejecting…" : "Reject plan") { reject() }
                .buttonStyle(QuietButtonStyle())
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.planReject)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func errorNotice(_ text: String) -> some View {
        NoticeView(tone: .error, text: text)
            .accessibilityIdentifier(AccessibilityID.planReviewError)
    }

    private func primaryButton(_ label: String, id: String, isOff: Bool, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(label)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
        .accessibilityIdentifier(id)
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
