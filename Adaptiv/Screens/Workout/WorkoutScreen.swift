import AdaptivKit
import SwiftUI

/// The web app's planned workout page: its plan, what came of it, and what can be done with it.
struct WorkoutScreen: View {
    let id: UUID

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    @State private var model: WorkoutModel
    @State private var writer = WorkoutWriteModel()
    @State private var sheet: PopupKind?
    @State private var showsHistory = false

    init(id: UUID) {
        self.id = id
        _model = State(initialValue: WorkoutModel(id: id))
    }

    var body: some View {
        let detail = model.state.value.map(WorkoutDetail.init)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop {
                    if let detail { menu(detail) }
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
        .sheet(isPresented: shows(.reschedule)) { menuContent(.reschedule) }
        .popup(isPresented: shows(.skip), title: "Skip workout") { menuContent(.skip) }
        .popup(isPresented: shows(.delete), title: "Delete this workout?") { menuContent(.delete) }
    }

    private func shows(_ kind: PopupKind) -> Binding<Bool> {
        Binding(get: { sheet == kind }, set: { if !$0, sheet == kind { sheet = nil } })
    }

    private func menuContent(_ kind: PopupKind) -> some View {
        WorkoutPopup(popup: kind, model: model, writer: writer) { perform($0) }
    }

    @ViewBuilder private func page(_ detail: WorkoutDetail?) -> some View {
        if let detail {
            if let error = model.state.error {
                refreshNotice(error)
            }
            // A failure with no popup and no pinned bar to show it in.
            if let failure = writer.failure, sheet == nil, showsOnPage(failure.command, detail: detail) {
                NoticeView(tone: .error, text: failure.message)
                    .accessibilityIdentifier(AccessibilityID.workoutError)
            }
            WorkoutContent(detail: detail)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    private func showsOnPage(_ command: WorkoutCommand, detail: WorkoutDetail) -> Bool {
        !(command == .start && detail.canStart)
    }

    /// Start, or back to the workout that runs.
    @ViewBuilder private func bottom(_ detail: WorkoutDetail) -> some View {
        if let running = detail.activeSessionId {
            BottomBar {
                StartButton(title: "Resume", identifier: AccessibilityID.workoutResume) {
                    navigator.open(.session(running))
                }
            }
        } else if detail.canStart {
            BottomBar {
                if let failure = writer.failure, failure.command == .start {
                    Text(failure.message)
                        .font(.dm(15))
                        .foregroundStyle(Theme.danger)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier(AccessibilityID.workoutError)
                }
                StartButton(
                    title: writer.running == .start ? "Starting…" : "Start workout",
                    identifier: AccessibilityID.workoutStart
                ) { perform(.start) }
                .disabled(writer.running != nil)
            }
        }
    }

    private func menu(_ detail: WorkoutDetail) -> some View {
        Menu {
            ForEach(detail.actions, id: \.self) { action in
                Button(role: action == .delete ? .destructive : nil) {
                    select(action)
                } label: {
                    Label(Self.title(action), systemImage: Self.symbol(action))
                }
                .accessibilityIdentifier(AccessibilityID.workoutAction(action.rawValue))
            }
            Button("Plan history", systemImage: "clock") { showsHistory = true }
                .accessibilityIdentifier(AccessibilityID.workoutHistory)
        } label: {
            CircleIcon(icon: .more)
        }
        .disabled(writer.running != nil)
        .accessibilityLabel("Workout actions")
        .accessibilityIdentifier(AccessibilityID.workoutMenu)
        .popup(isPresented: $showsHistory, title: "Plan history", subtitle: "Times shown in \(detail.timezone)") {
            PlanHistory(lines: [detail.revisionLine] + detail.history)
        }
    }

    private static func title(_ action: WorkoutViewData.MenuAction) -> String {
        switch action {
        case .edit: "Edit"
        case .reschedule: "Reschedule"
        case .skip: "Skip"
        case .unskip: "Unskip"
        case .delete: "Delete"
        }
    }

    private static func symbol(_ action: WorkoutViewData.MenuAction) -> String {
        switch action {
        case .edit: "pencil"
        case .reschedule: "calendar"
        case .skip: "forward.end"
        case .unskip: "arrow.uturn.backward"
        case .delete: "trash"
        }
    }

    private func select(_ action: WorkoutViewData.MenuAction) {
        writer.clearFailure()
        switch action {
        case .edit: navigator.open(.editWorkout(id))
        case .reschedule: sheet = .reschedule
        case .skip: sheet = .skip
        case .unskip: perform(.unskip)
        case .delete: sheet = .delete
        }
    }

    private func refreshNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            if error.isRetryable {
                SettingsLink(title: "Try again") { retry() }
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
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

    /// Pull to refresh and "Try again". The work is not tied to the gesture's task, which SwiftUI may
    /// cancel when the page redraws.
    private func refresh() async {
        await Task {
            guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
                return
            }
            // Read here, on the main actor: the child task below does not run on it.
            let bar = activeSession
            async let running = bar.load(userId: userId, api: dependencies.api)
            await load()
            _ = await running
        }.value
    }

    private func retry() {
        Task { await refresh() }
    }

    private func perform(_ command: WorkoutCommand) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            let result = await writer.perform(
                command, userId: userId, api: dependencies.api, logs: dependencies.logs, workout: model,
                changes: changes)
            guard case .done(let sessionId) = result else {
                // The workout is gone, so the screen says so and no popup stays over it.
                if model.state.value == nil {
                    sheet = nil
                }
                if let failure = writer.failure {
                    AccessibilityNotification.Announcement(failure.message).post()
                }
                return
            }
            sheet = nil
            if case .delete = command {
                navigator.close(.workout(id))
            }
            changes.changed()
            if let sessionId {
                navigator.open(.session(sessionId))
            }
        }
    }
}

private struct PlanHistory: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(lines, id: \.self) { line in
                Text(line).font(.dm(15)).foregroundStyle(Theme.foreground)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The popups of the menu.
private enum PopupKind: String, Identifiable {
    case reschedule, skip, delete
    var id: String { rawValue }
}

/// One of the menu's popups. It reads the workout and the writer itself, so that a reload behind it
/// shows at once and the next try names the revision that is there now.
private struct WorkoutPopup: View {
    let popup: PopupKind
    let model: WorkoutModel
    let writer: WorkoutWriteModel
    let perform: (WorkoutCommand) -> Void

    var body: some View {
        if let value = model.state.value {
            content(WorkoutDetail(value))
        }
    }

    @ViewBuilder private func content(_ detail: WorkoutDetail) -> some View {
        let error = writer.failure?.message
        let isBusy = writer.running != nil
        switch popup {
        case .reschedule:
            RescheduleSheet(date: detail.scheduledDate, isBusy: isBusy, error: error) { date, reason in
                perform(.reschedule(date: date, reason: reason, expectedRevision: detail.revision))
            }
        case .skip:
            SkipCard(isBusy: isBusy, error: error) { reason in
                perform(.skip(reason: reason))
            }
        case .delete:
            DeleteCard(paragraphs: detail.deleteWarning, isBusy: isBusy, error: error) {
                perform(.delete(expectedRevision: detail.revision))
            }
        }
    }
}
