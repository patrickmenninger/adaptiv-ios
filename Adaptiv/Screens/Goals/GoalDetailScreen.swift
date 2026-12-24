import AdaptivKit
import SwiftUI

/// The web app's goal page: the goal, its targets, what can be done with it and its milestones.
struct GoalDetailScreen: View {
    private enum Question {
        case archive, makePrimary
        case deleteMilestone(GoalPage.Milestone)
    }

    private struct SheetRequest: Identifiable {
        let id = UUID()
        /// Nil adds one.
        let milestone: GoalViewData.Milestone?
        let form: MilestoneForm
        let targetDate: CalendarDate?
    }

    let id: UUID

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model: RemoteViewModel<GoalViewData>
    @State private var writer = GoalWriteModel()
    @State private var notice: GoalPageNotice?
    @State private var question: Question?
    @State private var sheet: SheetRequest?

    init(id: UUID) {
        self.id = id
        _model = State(initialValue: RemoteViewModel(request: ViewRequest<GoalViewData>.goal(id)))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop {
                    if let view = model.value { menu(GoalPage(view)) }
                }
                page
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .ownTop()
        .task(id: loadKey) { await load() }
        // Both: a page that is covered may see the change only once it is back.
        .onChange(of: navigator.goalNotice) { takeNotice() }
        .onAppear { takeNotice() }
        .onReturnToForeground { Task { await load() } }
        .sheet(item: $sheet) { request in
            MilestoneFormSheet(
                isNew: request.milestone == nil, form: request.form, targetDate: request.targetDate,
                send: { body in await save(body, over: request.milestone) },
                saved: { notice = GoalPageNotice(goalID: id, text: $0) })
        }
        .alert(questionTitle, isPresented: isAsking, presenting: question) { asked in
            answers(asked)
        } message: { asked in
            questionText(asked)
        }
    }

    @ViewBuilder private var page: some View {
        if let view = model.value {
            let page = GoalPage(view)
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            GoalHeroCard(page: page)
            targets(page)
            if page.isArchived {
                Text(GoalPage.archivedText)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 14)
            }
            if let notice {
                noticeCard(notice, view: view)
            }
            GoalPlanSection(view: view)
            GoalMilestonesSection(
                page: page, isBusy: writer.running != nil,
                add: { openSheet(nil, view) },
                edit: { id in openSheet(id, view) },
                delete: { question = .deleteMilestone($0) })
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4).padding(.top, 14)
        }
    }

    @ViewBuilder private func noticeCard(_ notice: GoalPageNotice, view: GoalViewData) -> some View {
        NoticeView(tone: notice.isError ? .error : .info, text: notice.text)
            .padding(.top, 14)
            .accessibilityIdentifier(AccessibilityID.goalNotice)
        if notice.offersNewPlan, view.goalOpen, view.plan == nil {
            SettingsLink(title: "Plan a new one") { navigator.open(.planRequest(id)) }
                .accessibilityIdentifier(AccessibilityID.planNew)
        }
    }

    private func takeNotice() {
        guard let left = navigator.goalNotice, left.goalID == id else { return }
        navigator.goalNotice = nil
        notice = left
        AccessibilityNotification.Announcement(left.text).post()
    }

    @ViewBuilder private func targets(_ page: GoalPage) -> some View {
        if !page.targetLines.isEmpty || page.notes != nil {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(title: "Targets").padding(.bottom, 4)
                ForEach(Array(page.targetLines.enumerated()), id: \.offset) { line in
                    Text(line.element)
                        .font(.dm(16))
                        .foregroundStyle(Theme.foreground)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .overlay(alignment: .bottom) { Hairline() }
                }
                if let notes = page.notes {
                    Text(notes)
                        .font(.dm(15))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 10)
                }
            }
            .padding(.top, 24)
        }
    }

    @ViewBuilder private func menu(_ page: GoalPage) -> some View {
        if !page.isArchived {
            Menu {
                if page.canEdit {
                    Button("Edit goal", systemImage: "pencil") { navigator.open(.editGoal(id)) }
                        .accessibilityIdentifier(AccessibilityID.goalEdit)
                }
                if page.canMakePrimary {
                    Button("Make primary", systemImage: "star") {
                        if page.primaryWarning == nil {
                            perform(.makePrimary)
                        } else {
                            question = .makePrimary
                        }
                    }
                    .accessibilityIdentifier(AccessibilityID.goalMakePrimary)
                }
                ForEach(page.actions) { action in
                    Button(action.label) { perform(.status(action.status)) }
                        .accessibilityIdentifier(AccessibilityID.goalStatus(action.status.rawValue))
                }
                if page.canArchive {
                    Button("Archive", systemImage: "archivebox") { question = .archive }
                        .accessibilityIdentifier(AccessibilityID.goalStatus("archived"))
                }
            } label: {
                CircleIcon(icon: .more)
            }
            .disabled(writer.running != nil)
            .accessibilityLabel("Goal actions")
            .accessibilityIdentifier("goal.menu")
        }
    }

    // MARK: - Questions

    private var isAsking: Binding<Bool> {
        Binding(get: { question != nil }, set: { if !$0 { question = nil } })
    }

    private var questionTitle: String {
        switch question {
        case .archive: "Archive this goal?"
        case .makePrimary: "Make primary?"
        case .deleteMilestone(let milestone): "Delete \(milestone.name)?"
        case nil: ""
        }
    }

    @ViewBuilder private func answers(_ asked: Question) -> some View {
        switch asked {
        case .archive:
            Button(GoalPage.archiveLabel, role: .destructive) { perform(.status(.archived)) }
        case .makePrimary:
            Button("Make primary anyway") { perform(.makePrimary) }
        case .deleteMilestone(let milestone):
            Button("Delete milestone", role: .destructive) { perform(.deleteMilestone(milestone.id)) }
        }
        Button("Cancel", role: .cancel) {}
    }

    @ViewBuilder private func questionText(_ asked: Question) -> some View {
        if case .makePrimary = asked, let warning = model.value.flatMap({ GoalPage($0).primaryWarning }) {
            Text(warning)
        }
    }

    // MARK: - Loading and writing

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

    private func openSheet(_ milestoneID: UUID?, _ view: GoalViewData) {
        let targetDate = view.goal.targetDate
        if let milestoneID {
            guard let milestone = view.goal.milestones.first(where: { $0.id == milestoneID }),
                let form = MilestoneForm(milestone)
            else { return }
            sheet = SheetRequest(milestone: milestone, form: form, targetDate: targetDate)
        } else {
            sheet = SheetRequest(
                milestone: nil, form: MilestoneForm(today: view.today, goalTargetDate: targetDate),
                targetDate: targetDate)
        }
    }

    private func write(_ write: GoalWrite) async -> GoalWriteModel.Outcome {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
            return .ignored
        }
        notice = nil
        let outcome = await writer.perform(
            write, goalID: id, userId: userId, dependencies: dependencies, changes: changes)
        switch outcome {
        case .done(let message), .failed(let message):
            AccessibilityNotification.Announcement(message).post()
        case .ignored:
            break
        }
        return outcome
    }

    private func perform(_ change: GoalWrite) {
        Task {
            switch await write(change) {
            case .done(let message): notice = GoalPageNotice(goalID: id, text: message)
            case .failed(let message): notice = GoalPageNotice(goalID: id, isError: true, text: message)
            case .ignored: break
            }
        }
    }

    private func save(_ body: MilestoneBody, over milestone: GoalViewData.Milestone?) async -> GoalWriteModel.Outcome {
        if let milestone {
            return await write(.updateMilestone(milestone.id, body))
        }
        let existing = Set(model.value?.goal.milestones.map(\.id) ?? [])
        return await write(.createMilestone(body, existing: existing))
    }
}
