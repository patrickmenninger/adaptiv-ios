import AdaptivKit
import SwiftUI

/// The web app's general workout page: what it holds, starting it, planning it on days, what of it is
/// coming and what was done before.
struct TemplateDetailScreen: View {
    /// What the assign sheet was opened with, so that it does not change while the page reloads.
    private struct AssignRequest: Identifiable {
        let id = UUID()
        let view: TemplateDetailViewData
    }

    private struct Added {
        let message: String
        let date: CalendarDate?
    }

    let id: UUID

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    @State private var model: TemplateModel
    @State private var actions = TemplateActionModel()
    @State private var assign: AssignRequest?
    @State private var added: Added?
    @State private var isAskingToArchive = false

    init(id: UUID) {
        self.id = id
        _model = State(initialValue: TemplateModel(id: id))
    }

    var body: some View {
        let detail = model.state.value.map { TemplateDetail($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop {
                    if let detail, !detail.isArchived { menu }
                }
                page(detail)
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await refresh() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let detail { bottom(detail) }
        }
        .screenBackground()
        .ownTop()
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .sheet(item: $assign) { request in
            AssignSheet(view: request.view) { result in
                added = Added(
                    message: AssignRules.success(days: result.dates.count, replaced: result.replaced),
                    date: result.dates.first)
                changes.changed()
            }
        }
        .alert("Archive this workout?", isPresented: $isAskingToArchive) {
            Button("Archive workout", role: .destructive) { archive() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Archive this workout? Days already planned and your past sessions stay.")
        }
    }

    private var menu: some View {
        Menu {
            Button {
                navigator.open(.editTemplate(id))
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button(role: .destructive) {
                isAskingToArchive = true
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
        } label: {
            CircleIcon(icon: .more)
        }
        .disabled(actions.running != nil)
        .accessibilityLabel("Workout actions")
        .accessibilityIdentifier(AccessibilityID.templateMenu)
    }

    @ViewBuilder private func page(_ detail: TemplateDetail?) -> some View {
        if let detail {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            PageTitle(
                icon: WorkoutStyle.icon(detail.type), color: WorkoutStyle.color(detail.type), title: detail.title,
                subtitle: detail.isArchived ? "Archived" : detail.subtitle)
            .padding(.top, 14)
            PlanBody(
                plan: detail.workoutPlan, type: detail.type, instructions: detail.instructions,
                openExercise: { navigator.open(.exercise($0)) })
            TemplateHistoryView(
                detail: detail, isOlderPage: model.before != nil, page: { show(before: $0) })
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    /// The answer about the running workout is newer than the page's, once there is one.
    private var isBlocked: Bool {
        if let current = activeSession.value { return current.session != nil }
        return model.state.value?.hasActiveSession == true
    }

    /// Start now or plan it on days; an archived one can only be restored.
    private func bottom(_ detail: TemplateDetail) -> some View {
        BottomBar {
            if let failure = actions.failure {
                Text(failure)
                    .font(.dm(15))
                    .foregroundStyle(Theme.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier(AccessibilityID.templateError)
            }
            if let added { addedNotice(added) }
            if detail.isArchived {
                Button(actions.running == .restore ? "Restoring…" : "Restore workout") { restore() }
                    .buttonStyle(.pill(.large))
                    .disabled(actions.running != nil)
                    .accessibilityIdentifier(AccessibilityID.templateRestore)
            } else {
                HStack(spacing: 10) {
                    Button("Plan") {
                        if let view = model.state.value { assign = AssignRequest(view: view) }
                    }
                    .buttonStyle(.pill(.largeQuiet))
                    .frame(maxWidth: 120)
                    .disabled(actions.running != nil)
                    .accessibilityLabel("Plan on days")
                    .accessibilityIdentifier(AccessibilityID.templateAssign)
                    if isBlocked, let running = activeSession.value?.session?.id {
                        StartButton(title: "Resume", identifier: AccessibilityID.startRunning) {
                            navigator.open(.session(running))
                        }
                    } else {
                        StartButton(
                            title: actions.running == .start ? "Starting…" : "Start workout",
                            identifier: AccessibilityID.templateStart
                        ) { start() }
                        .disabled(actions.running != nil || isBlocked)
                    }
                }
            }
        }
    }

    private func addedNotice(_ added: Added) -> some View {
        HStack(spacing: 8) {
            Text(added.message)
                .font(.dm(15, .medium))
                .foregroundStyle(Theme.foreground)
                .accessibilityIdentifier(AccessibilityID.templateAdded)
            Spacer(minLength: 0)
            Button("Calendar") { navigator.openCalendar(.month, date: added.date) }
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.templateViewCalendar)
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

    private func show(before: String?) {
        model.before = before
        Task { await load() }
    }

    private func start() {
        guard let dependencies = session.dependencies else { return }
        Task {
            if let sessionId = await actions.start(
                id, api: dependencies.api, logs: dependencies.logs, changes: changes)
            {
                navigator.open(.session(sessionId))
                changes.changed()
            } else {
                announce()
            }
        }
    }

    private func archive() {
        guard let dependencies = session.dependencies else { return }
        Task {
            if await actions.archive(id, api: dependencies.api, changes: changes) {
                // Left first, so that this screen does not reload on its way out.
                navigator.close(.template(id))
                changes.changed()
            } else {
                announce()
            }
        }
    }

    private func restore() {
        guard let dependencies = session.dependencies else { return }
        Task {
            if await actions.restore(id, api: dependencies.api, changes: changes) {
                changes.changed()
            } else {
                announce()
            }
        }
    }

    private func announce() {
        if let failure = actions.failure {
            AccessibilityNotification.Announcement(failure).post()
        }
    }
}
