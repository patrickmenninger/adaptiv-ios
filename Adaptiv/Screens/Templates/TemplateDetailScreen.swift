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
            VStack(alignment: .leading, spacing: 16) {
                page(detail)
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let detail, !detail.isArchived {
                    menu
                }
            }
        }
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
            Image(systemName: "ellipsis.circle")
                .accessibilityLabel("Workout actions")
        }
        .disabled(actions.running != nil)
        .accessibilityIdentifier(AccessibilityID.templateMenu)
    }

    @ViewBuilder private func page(_ detail: TemplateDetail?) -> some View {
        if let detail {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            header(detail)
            if detail.isArchived {
                restoreButton
            } else {
                startAndAssign
            }
            if let failure = actions.failure {
                NoticeView(tone: .error, text: failure)
                    .accessibilityIdentifier(AccessibilityID.templateError)
            }
            TemplatePlanView(detail: detail)
            TemplateHistoryView(
                detail: detail, isOlderPage: model.before != nil, page: { show(before: $0) })
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    private func header(_ detail: TemplateDetail) -> some View {
        VStack(spacing: 6) {
            Image(systemName: WorkoutStyle.symbol(detail.type))
                .font(.title)
                .foregroundStyle(WorkoutStyle.color(detail.type))
                .accessibilityHidden(true)
            Text(detail.title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(detail.subtitle)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            if detail.isArchived {
                Text("Archived")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.warn)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var restoreButton: some View {
        Button {
            restore()
        } label: {
            Text(actions.running == .restore ? "Restoring…" : "Restore workout")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(AccentButtonStyle())
        .disabled(actions.running != nil)
        .accessibilityIdentifier(AccessibilityID.templateRestore)
    }

    /// The answer about the running workout is newer than the page's, once there is one.
    private var isBlocked: Bool {
        if let current = activeSession.value { return current.session != nil }
        return model.state.value?.hasActiveSession == true
    }

    @ViewBuilder private var startAndAssign: some View {
        VStack(spacing: 10) {
            Button {
                start()
            } label: {
                Text(actions.running == .start ? "Starting…" : "Start now")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(actions.running != nil || isBlocked)
            .accessibilityIdentifier(AccessibilityID.templateStart)
            if isBlocked {
                blockedNotice
            }
            Button {
                if let view = model.state.value { assign = AssignRequest(view: view) }
            } label: {
                Text("Assign to days")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(actions.running != nil)
            .accessibilityIdentifier(AccessibilityID.templateAssign)
            if let added {
                addedNotice(added)
            }
        }
    }

    private var blockedNotice: some View {
        VStack(spacing: 4) {
            Text(StartRules.blockedMessage)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            if let running = activeSession.value?.session?.id {
                Button("Go to the running workout") { navigator.open(.session(running)) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.startRunning)
            }
        }
    }

    private func addedNotice(_ added: Added) -> some View {
        VStack(spacing: 4) {
            Text(added.message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.good)
                .accessibilityIdentifier(AccessibilityID.templateAdded)
            Button("View calendar") { navigator.openCalendar(.month, date: added.date) }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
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
