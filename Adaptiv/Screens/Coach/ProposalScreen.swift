import AdaptivKit
import SwiftUI

/// The web app's page of one coach proposal: what would change, then approve or reject. Kept in
/// memory only.
struct ProposalScreen: View {
    let id: UUID

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model: RemoteViewModel<ProposalViewData>
    /// Built once per answer, not on every keystroke.
    @State private var page: ProposalPage?
    /// Nil until the first answer with workouts by week, which opens its first week.
    @State private var openWeeks: Set<CalendarDate>?
    @State private var note = ""
    @State private var writer = ProposalWriteModel()
    @State private var failure: Problem?
    /// Sent and on its way out.
    @State private var isSent = false

    /// What went wrong, shown where the button is.
    private struct Problem {
        let write: ProposalWrite
        let message: String
    }

    init(id: UUID) {
        self.id = id
        _model = State(initialValue: RemoteViewModel(request: ViewRequest<ProposalViewData>.coachProposal(id)))
    }

    var body: some View {
        ScrollView {
            // Not a lazy stack: the page froze in one while it was scrolled.
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
            .disabled(isBusy)
        }
        .refreshable { await refresh() }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle(page?.title ?? ProposalPageText.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .leaveGuard(isDirty: isDirty, isBusy: writer.running != nil, title: "Discard your note?")
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .onChange(of: model.value, initial: true) { show(model.value) }
    }

    private var isDirty: Bool { !isSent && page?.decision != nil && !note.isEmpty }

    private var isBusy: Bool { writer.running != nil || isSent }

    // MARK: - The page

    @ViewBuilder private var content: some View {
        if let view = model.value {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            loaded(view)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func loaded(_ view: ProposalViewData) -> some View {
        switch view {
        case .proposal:
            if let page {
                proposal(page)
            }
        // With its goal named, the plan's review takes this screen's place.
        case .planReview(_, let goalID):
            if goalID == nil {
                NoticeView(tone: .warning, text: ProposalPageText.planWithoutGoalText)
            } else {
                LoadingCards()
            }
        case .unknown:
            NoticeView(tone: .warning, text: ProposalPageText.unknownStateText)
        }
    }

    @ViewBuilder private func proposal(_ page: ProposalPage) -> some View {
        ProposalIntro(page: page)
        if let changes = page.changes {
            PlanReviewHeading(text: page.changesTitle)
            ProposalChanges(
                changes: changes, expanded: Binding(get: { openWeeks ?? [] }, set: { openWeeks = $0 }))
        }
        if let decision = page.decision {
            decisions(decision)
        }
        if let outcome = page.outcome {
            // A proposal that closed while something was being sent still says what happened.
            if let failure {
                errorNotice(failure.message)
            }
            ProposalOutcome(outcome: outcome)
        }
    }

    @ViewBuilder private func decisions(_ decision: ProposalPage.Decision) -> some View {
        PlanReviewHeading(text: ProposalPage.decisionTitle)
        Text(ProposalPage.decisionHint)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
        if let reason = decision.blockedReason {
            Text(reason)
                .font(.subheadline)
                .foregroundStyle(Theme.foreground)
                .accessibilityIdentifier(AccessibilityID.proposalBlocked)
        }
        if let failure, failure.write == .approve {
            errorNotice(failure.message)
        }
        approveButton(isOff: isBusy || !decision.canApprove)
        if decision.canReject {
            rejectCard
        }
    }

    private func approveButton(isOff: Bool) -> some View {
        Button(action: approve) {
            Text(writer.running == .approve ? ProposalPage.approvingLabel : ProposalPage.approveLabel)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
        .accessibilityIdentifier(AccessibilityID.proposalApprove)
    }

    private var rejectCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ProposalPage.rejectTitle)
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            BuilderField(label: ProposalPage.noteLabel) {
                TextField("", text: $note.limited(to: ProposalNote.limit), axis: .vertical)
                    .lineLimit(2...8)
                    .builderInput()
                    .accessibilityLabel("Note")
                    .accessibilityIdentifier(AccessibilityID.proposalNote)
            }
            if let failure, failure.write == .reject {
                errorNotice(failure.message)
            }
            Button(writer.running == .reject ? ProposalPage.rejectingLabel : ProposalPage.rejectLabel) { reject() }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier(AccessibilityID.proposalReject)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func errorNotice(_ text: String) -> some View {
        NoticeView(tone: .error, text: text)
            .accessibilityIdentifier(AccessibilityID.proposalError)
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

    private func show(_ view: ProposalViewData?) {
        switch view {
        case .proposal(let detail)?:
            let built = ProposalPage(detail)
            page = built
            if openWeeks == nil, case .create(_, let weeks)? = built.changes {
                openWeeks = Set(weeks.prefix(1).map(\.id))
            }
        case .planReview(let proposalID, let goalID?)?:
            page = nil
            navigator.replace(.coachProposal(id), with: .planReview(goalID: goalID, proposalID: proposalID))
        default:
            page = nil
        }
    }

    // MARK: - Sending

    private func approve() {
        guard page?.decision?.canApprove == true else { return }
        send(.approve)
    }

    private func reject() {
        guard page?.decision?.canReject == true else { return }
        if let problem = ProposalNote.problem(note) {
            fail(.reject, problem)
            return
        }
        send(.reject(ProposalNote.body(note)))
    }

    private func fail(_ write: ProposalWrite, _ message: String) {
        failure = Problem(write: write, message: message)
        AccessibilityNotification.Announcement(message).post()
    }

    private func send(_ command: ProposalCommand) {
        guard writer.running == nil, !isSent, case .signedIn(let userId, _) = session.state,
            let dependencies = session.dependencies
        else { return }
        Keyboard.hide()
        failure = nil
        Task {
            switch await writer.perform(
                command, id: id, userId: userId, dependencies: dependencies, changes: changes)
            {
            case .done(let notice):
                isSent = true
                navigator.coachNotice = LeftCoachNotice(notice: notice, tab: navigator.tab)
                navigator.showCoach(leaving: .coachProposal(id))
            case .failed(let message):
                fail(command.write, message)
                // The proposal may have been decided or gone stale.
                await load()
            case .ignored:
                break
            }
        }
    }
}
