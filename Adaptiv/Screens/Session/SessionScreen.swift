import AdaptivKit
import SwiftUI

/// A running strength workout's logger, a running cardio workout's session, or the finished page of any
/// other.
struct SessionScreen: View {
    let id: UUID

    // Not private: a private property would make the memberwise initializer private.
    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @Environment(AppNavigator.self) var navigator
    @State var model = RemoteViewModel<ActiveSessionViewData>()
    @State var writer = SessionDiscardModel()
    @State var isConfirming = false
    /// The logger said that the session is over, which the running workout may not have caught up with.
    @State var isOver = false
    /// This device holds a strength log of the session, so the logger can open without the server.
    @State var holdsLog = false
    /// The same for a cardio log.
    @State var holdsCardio = false

    var body: some View {
        Group {
            if isOver || (model.value != nil && running == nil) {
                FinishedWorkoutScreen(id: id)
                    .safeAreaInset(edge: .top, spacing: 0) { LeftoverLogNotice(id: id) }
            } else if showsLogger, let logs = session.dependencies?.logs {
                StrengthLoggerScreen(
                    id: id, logs: logs,
                    discard: StrengthLoggerScreen.Discard(
                        failure: writer.failure, isRunning: writer.isRunning, ask: { isConfirming = true }),
                    ended: { isOver = true })
            } else if showsCardio, let logs = session.dependencies?.logs {
                CardioSessionScreen(
                    id: id, logs: logs,
                    discard: StrengthLoggerScreen.Discard(
                        failure: writer.failure, isRunning: writer.isRunning, ask: { isConfirming = true }),
                    ended: { isOver = true })
            } else {
                runningScreen
            }
        }
        .task(id: loadKey) {
            holdsLog = session.dependencies?.logs.holdsStrengthLog(id) == true
            holdsCardio = session.dependencies?.logs.holdsCardioLog(id) == true
            await load()
        }
        .onReturnToForeground { Task { await load() } }
        .onChange(of: shown, initial: true) { _, feature in
            if let feature { Usage.count(feature) }
        }
        .alert("Discard this workout?", isPresented: $isConfirming) {
            Button("Discard", role: .destructive) { discard() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(ActiveSessionViewData.Session.discardConfirmation)
        }
    }

    /// Which of the three pages this is, once that is known.
    private var shown: UsageFeature? {
        if isOver || (model.value != nil && running == nil) { return .finishedWorkout }
        return showsLogger ? .sessionStrength : showsCardio ? .sessionCardio : nil
    }

    private var showsLogger: Bool {
        if let running { return running.kind.value == .strength }
        // Until the running workout is known, what is on this device can be logged.
        return model.value == nil && holdsLog
    }

    private var showsCardio: Bool {
        if let running { return running.kind.value == .cardio }
        return model.value == nil && holdsCardio
    }

    private var runningScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                page
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(running == nil ? "Workout" : "Workout in progress")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var running: ActiveSessionViewData.Session? {
        model.value?.session.flatMap { $0.id == id ? $0 : nil }
    }

    @ViewBuilder private var page: some View {
        if let failure = writer.failure {
            NoticeView(tone: .error, text: failure)
                .accessibilityIdentifier(AccessibilityID.sessionError)
        }
        if let running {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. \(error.message)")
            }
            inProgress(running)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 2)
        }
    }

    private func inProgress(_ running: ActiveSessionViewData.Session) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                Image(systemName: WorkoutStyle.symbol(running.workoutType))
                    .font(.largeTitle)
                    .foregroundStyle(WorkoutStyle.color(running.workoutType))
                    .accessibilityHidden(true)
                Text(running.displayTitle)
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(running.dockTime(now: context.date))
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(WorkoutStyle.color(running.workoutType))
                }
                Text("This version of the app cannot record this workout. Log it in the web app.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .multilineTextAlignment(.center)
            .padding(20)
            .frame(maxWidth: .infinity)
            .card()

            Button(role: .destructive) {
                isConfirming = true
            } label: {
                Text(writer.isRunning ? "Discarding…" : "Discard workout")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(writer.isRunning)
            .accessibilityIdentifier(AccessibilityID.sessionDiscard)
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

    private func discard() {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            let isGone = await writer.discard(
                id, userId: userId, api: dependencies.api, session: model, changes: changes)
            if isGone {
                dependencies.logs.finished(id)
                // Left first, so that this screen does not reload to say the workout is not running.
                navigator.close(.session(id))
                changes.changed()
            } else if let failure = writer.failure {
                AccessibilityNotification.Announcement(failure).post()
            }
        }
    }
}
