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
    @State private var tab = LiveTab.workout

    init(id: UUID, logs: SessionLogStore, discard: Discard, ended: @escaping () -> Void) {
        let model = StrengthLoggerModel(sessionId: id, logs: logs)
        _model = State(initialValue: model)
        _edits = State(initialValue: LoggerEdits(model: model))
        self.discard = discard
        self.ended = ended
    }

    var body: some View {
        let log = model.unreadable == nil && !model.storageFailed ? model.log : nil
        LiveCard(
            type: "strength", title: LoggerText.title(log?.info), date: log.flatMap(LoggerText.date),
            isPaused: log?.isPaused == true,
            togglePause: log == nil ? nil : { model.edit { $0.togglePause(now: Date()) } },
            finish: {
                Keyboard.hide()
                step = .confirm
            }, isBusy: model.isSending || discard.isRunning, tab: $tab, refresh: refresh
        ) {
            if let log { options(log) }
        } stats: {
            if let log { stats(log) }
        } page: { proxy in
            content(proxy)
                // What opens here must not stay behind the bar at the bottom.
                .onChange(of: edits.form) { _, form in
                    if form != nil { show(LoggerReasonForm.anchor, at: .center, proxy) }
                }
                .onChange(of: edits.isReordering) { _, isReordering in
                    if isReordering { show(LoggerReorderCard.anchor, at: .top, proxy) }
                }
        } bottom: {
            restBar
        }
        .finishPopup(step: $step) {
            LoggerFinishPanel(
                step: $step, failure: model.failure, isSending: model.isSending, isDiscarding: discard.isRunning,
                finish: { finish(.completed, reason: nil) }, endEarly: { finish(.incomplete, reason: $0) },
                discard: discard.ask)
        }
        .modifier(LoggerPresentations(model: model, edits: edits))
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

    private func stats(_ log: SessionLog) -> some View {
        let totals = log.stats
        let volume = StepItem.split(LoggerText.volume(totals, unit: log.unit), label: "volume")
        return HStack(alignment: .top) {
            ElapsedStat(log: log)
            Spacer()
            Stat(value: "\(totals.done)", unit: "/ \(totals.total)", label: "exercises done")
                .accessibilityIdentifier(AccessibilityID.loggerExercises)
            Spacer()
            Stat(value: volume.value, unit: volume.unit, label: "volume")
                .accessibilityIdentifier(AccessibilityID.loggerVolume)
        }
        .padding(.trailing, 10)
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
        VStack(alignment: .leading, spacing: 0) {
            notices(log)
            switch tab {
            case .workout: exercises(log, state)
            case .notes: LoggerNotesCard(log: log, edit: { change in _ = model.edit { change(&$0.notes) } })
            }
        }
        .padding(.top, 8)
        // Exercises added or swapped in need their earlier sets. On one view, so that it runs once.
        .onChange(of: log.blocks.map(\.exerciseId)) { loadPerformance() }
        .disabled(model.isSending || discard.isRunning)
        .onChange(of: state.activeKey) { _, key in
            // The exercise or superset that is now open.
            if let key { withAnimation { proxy.scrollTo(key, anchor: .top) } }
        }
    }

    @ViewBuilder private func exercises(_ log: SessionLog, _ state: LoggerState) -> some View {
        if log.blocks.isEmpty {
            EmptyPart(title: "No exercises yet") {
                Text("Add the first one below").font(.dm(15)).foregroundStyle(Theme.muted)
            }
        }
        if edits.isReordering {
            LoggerReorderCard(
                log: log, state: state, move: { edits.problem = model.move($0, by: $1) },
                done: { edits.isReordering = false })
        } else {
            LoggerExerciseList(model: model, edits: edits, log: log, state: state)
        }
        Button("Add an exercise") {
            Keyboard.hide()
            edits.sheet = .add
        }
        .font(.dm(15, .semibold))
        .foregroundStyle(Theme.structureText)
        .frame(minHeight: 48)
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.loggerAddExercise)
        if !log.changes.isEmpty {
            LoggerChangesList(changes: log.changes) { edits.delete($0) }
        }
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

    @ViewBuilder private func options(_ log: SessionLog) -> some View {
        changeActions(log)
        Divider()
        Button("End early") {
            Keyboard.hide()
            step = .endEarly
        }
        Button("Discard workout", role: .destructive, action: discard.ask)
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
                step = nil
                RecordWatch.shared.finished(model.sessionId)
                ended()
            } else if let failure = model.failure {
                AccessibilityNotification.Announcement(failure).post()
            }
        }
    }
}
