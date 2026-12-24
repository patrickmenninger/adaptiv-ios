import AdaptivKit
import SwiftUI
import UIKit

/// The strength workout in progress: the web app's `logger.tsx`. Everything is kept on this device and
/// nothing is sent before Finish, End early or Discard.
struct StrengthLoggerScreen: View {
    /// Discarding is the session screen's, which owns the question and the write.
    struct Discard {
        let failure: String?
        let isRunning: Bool
        let ask: () -> Void
    }

    let discard: Discard
    /// The session is finished, or no longer a running one.
    let ended: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @Environment(WorkoutCoordinator.self) var workout: WorkoutCoordinator?
    @State private var model: StrengthLoggerModel
    @State private var edits: LoggerEdits
    @State private var step: LoggerFinishPanel.Step?

    init(id: UUID, logs: SessionLogStore, discard: Discard, ended: @escaping () -> Void) {
        let model = StrengthLoggerModel(sessionId: id, logs: logs)
        _model = State(initialValue: model)
        _edits = State(initialValue: LoggerEdits(model: model))
        self.discard = discard
        self.ended = ended
    }

    private static let finishAnchor = "logger.finishPanel"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // A plain stack, so that every part exists for VoiceOver.
                VStack(alignment: .leading, spacing: 12) {
                    content(proxy)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await refresh() }
            // Above the tab bar; the content scrolls clear of it.
            .safeAreaInset(edge: .bottom, spacing: 0) { restBar }
            .toolbar { toolbar(proxy) }
            // What opens here must not stay behind the tab bar.
            .onChange(of: edits.form) { _, form in
                if form != nil { show(LoggerReasonForm.anchor, at: .center, proxy) }
            }
            .onChange(of: edits.isReordering) { _, isReordering in
                if isReordering { show(LoggerReorderCard.anchor, at: .top, proxy) }
            }
        }
        .modifier(LoggerPresentations(model: model, edits: edits))
        .screenBackground()
        .navigationTitle("Workout in progress")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .task { await model.followLog() }
        // An open logger of a running workout has its activity and its alert.
        .task(id: model.log != nil) {
            if model.log != nil { await workout?.sync(model.sessionId) }
        }
        .onReturnToForeground {
            model.reloadLog()
            Task { await load() }
        }
        // As in the web app, a tap on a filled-in value selects it, so that typing replaces it.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField else { return }
            Task { @MainActor in field.selectAll(nil) }
        }
        .alert("Already finished", isPresented: isAlreadyFinished) {
            Button("Remove from this phone", role: .destructive) {
                model.dropLog(changes: changes)
                ended()
            }
            Button("Keep", role: .cancel) {}
        } message: {
            Text(model.alreadyFinished ?? "")
        }
    }

    @ViewBuilder private var restBar: some View {
        if model.unreadable == nil, !model.storageFailed, let log = model.log, !log.isOver,
            let timer = log.restTimer
        {
            LoggerRestBar(
                label: log.restLabel(timer), timer: timer, note: workout?.alertNote,
                adjust: { seconds in _ = model.edit { $0.adjustRest(by: seconds, now: Date()) } },
                skip: { _ = model.edit { $0.skipRest() } }
            )
            .disabled(model.isSending || discard.isRunning)
        }
    }

    private var isAlreadyFinished: Binding<Bool> {
        Binding(
            get: { model.alreadyFinished != nil },
            set: { if !$0 { model.alreadyFinished = nil } })
    }

    @ViewBuilder private func content(_ proxy: ScrollViewProxy) -> some View {
        if let failure = discard.failure {
            NoticeView(tone: .error, text: failure)
                .accessibilityIdentifier(AccessibilityID.sessionError)
        }
        if model.storageFailed {
            ErrorView(
                title: "Saved log unavailable",
                message: "The log of this workout on this phone could not be opened. Nothing was deleted.",
                retry: { retry() })
        } else if let reason = model.unreadable {
            unreadable(reason)
        } else if let log = model.log {
            logger(log, proxy: proxy)
        } else if let error = model.live.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 3)
        }
    }

    private func unreadable(_ reason: SessionLogStore.Unreadable) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NoticeView(tone: .warning, text: LoggerText.unreadable(reason))
            if model.live.value != nil {
                Button("Start a new log") { model.startNewLog() }
                    .buttonStyle(AccentButtonStyle())
                    .accessibilityIdentifier(AccessibilityID.loggerStartNewLog)
            } else if let error = model.live.error {
                ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
            } else {
                LoadingCards(count: 2)
            }
        }
    }

    @ViewBuilder private func logger(_ log: SessionLog, proxy: ScrollViewProxy) -> some View {
        let state = LoggerState(log, choice: model.choice)
        Group {
            LoggerHeader(log: log, togglePause: { model.edit { $0.togglePause(now: Date()) } })
                // Exercises added or swapped in need their earlier sets. On one view, so that it runs once.
                .onChange(of: log.blocks.map(\.exerciseId)) { loadPerformance() }
            notices(log)
            if log.blocks.isEmpty {
                EmptyCard(title: "No exercises yet", hint: "Add one below.")
            }
            if edits.isReordering {
                LoggerReorderCard(
                    log: log, state: state, move: { edits.problem = model.move($0, by: $1) },
                    done: { edits.isReordering = false })
            } else {
                LoggerExerciseList(model: model, edits: edits, log: log, state: state)
            }
            addExercise
            LoggerNotesCard(log: log, edit: { change in _ = model.edit { change(&$0.notes) } })
            if !log.changes.isEmpty {
                LoggerChangesList(changes: log.changes) { edits.delete($0) }
            }
        }
        .disabled(model.isSending || discard.isRunning)
        .onChange(of: state.activeKey) { _, key in
            // The exercise or superset that is now open.
            if let key { withAnimation { proxy.scrollTo(key, anchor: .top) } }
        }
        LoggerFinishPanel(
            step: $step, failure: model.failure, isSending: model.isSending, isDiscarding: discard.isRunning,
            finish: { finish(.completed, reason: nil) },
            endEarly: { finish(.incomplete, reason: $0) },
            discard: discard.ask
        )
        .id(Self.finishAnchor)
        // What opens or is said here must not stay behind the tab bar.
        .onChange(of: step) { _, step in
            if step != nil { showFinishPanel(proxy) }
        }
        .onChange(of: model.failure) { _, failure in
            if failure != nil { showFinishPanel(proxy) }
        }
    }

    private var addExercise: some View {
        Button {
            Keyboard.hide()
            edits.sheet = .add
        } label: {
            Label("Add Exercise", systemImage: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.loggerAddExercise)
    }

    /// The actions of the workout menu that change the exercises.
    @ViewBuilder private func changeActions(_ log: SessionLog) -> some View {
        Button("Add exercise") {
            Keyboard.hide()
            edits.sheet = .add
        }
        if log.blocks.filter({ $0.supersetId == nil }).count >= 2 {
            Button("Create superset") {
                Keyboard.hide()
                edits.sheet = .superset
            }
        }
        if log.blocks.count >= 2 {
            Button("Reorder exercises") {
                Keyboard.hide()
                edits.isReordering = true
            }
        }
        Button("Note a change from the plan") {
            Keyboard.hide()
            edits.sheet = .note
        }
    }

    @ViewBuilder private func notices(_ log: SessionLog) -> some View {
        if model.saveFailed {
            NoticeView(tone: .error, text: LoggerText.notSaved)
                .accessibilityIdentifier(AccessibilityID.loggerSaveFailed)
        }
        if let error = model.live.error {
            VStack(alignment: .leading, spacing: 4) {
                NoticeView(tone: .warning, text: "\(LoggerText.offline) \(error.message)")
                    .accessibilityIdentifier(AccessibilityID.loggerOffline)
                Button("Try again") { retry() }
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
        if !log.startedHere {
            NoticeView(tone: .warning, text: LoggerText.startedElsewhere)
                .accessibilityIdentifier(AccessibilityID.loggerElsewhere)
        }
        if model.performanceFailed || (model.live.value == nil && model.live.error != nil) {
            Text("Previous performance could not be loaded.")
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
    }

    @ToolbarContentBuilder private func toolbar(_ proxy: ScrollViewProxy) -> some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { Keyboard.hide() }
        }
        if let log = model.log {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    changeActions(log)
                    Divider()
                    Button(log.isPaused ? "Resume workout" : "Pause workout") {
                        model.edit { $0.togglePause(now: Date()) }
                    }
                    Button("End early (incomplete)") {
                        Keyboard.hide()
                        step = .endEarly
                        // Also when the form is open already, further down.
                        showFinishPanel(proxy)
                    }
                    Button("Discard workout", role: .destructive, action: discard.ask)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Workout options")
                }
                .disabled(model.isSending || discard.isRunning)
                .accessibilityIdentifier(AccessibilityID.loggerOptions)
            }
        }
    }

    private func showFinishPanel(_ proxy: ScrollViewProxy) {
        show(Self.finishAnchor, at: .bottom, proxy)
    }

    /// A moment later, when what was just opened has its place.
    private func show(_ anchor: String, at point: UnitPoint, _ proxy: ScrollViewProxy) {
        Task { @MainActor in
            withAnimation { proxy.scrollTo(anchor, anchor: point) }
        }
    }

    private func loadPerformance() {
        guard let dependencies = session.dependencies else { return }
        Task { await model.loadPerformance(api: dependencies.api) }
    }

    // MARK: - Loading and writing

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard let dependencies = session.dependencies else { return }
        if await !model.load(api: dependencies.api) { ended() }
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }

    private func finish(_ outcome: FinishOutcome, reason: String?) {
        guard let dependencies = session.dependencies else { return }
        Keyboard.hide()
        Task {
            if await model.finish(outcome, reason: reason, api: dependencies.api, changes: changes) {
                ended()
            } else if let failure = model.failure {
                AccessibilityNotification.Announcement(failure).post()
            }
        }
    }
}
