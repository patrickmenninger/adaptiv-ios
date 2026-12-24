import AdaptivKit
import SwiftUI
import UIKit

/// The cardio workout in progress: the web app's `cardio-session.tsx`. Steps, notes and changes are kept on
/// this device; nothing but the results and Discard is sent before Finish or End early.
struct CardioSessionScreen: View {
    /// What the step editor was opened with.
    struct Editing {
        let before: [DraftStep]
        var draft: CardioDraft
        let intervals: [Interval]
        /// The started step, or nil when none was started (nothing is done, nothing is locked).
        var currentIndex: Int?
        var locked: Set<UUID>
    }

    let discard: StrengthLoggerScreen.Discard
    /// The session is finished, or no longer a running one.
    let ended: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @Environment(WorkoutCoordinator.self) var workout: WorkoutCoordinator?
    @State private var model: CardioSessionModel
    @State private var step: LoggerFinishPanel.Step?
    @State private var editing: Editing?
    @State private var resultsOpen = false
    /// Counted up for each haptic.
    @State private var moves = 0
    @State private var endSignals = 0
    /// The timed step whose end has been signalled or missed.
    @State private var playedEnd: String?

    init(id: UUID, logs: SessionLogStore, discard: StrengthLoggerScreen.Discard, ended: @escaping () -> Void) {
        _model = State(initialValue: CardioSessionModel(sessionId: id, logs: logs))
        self.discard = discard
        self.ended = ended
    }

    private static let finishAnchor = "cardio.finishPanel"
    private static let editorAnchor = "cardio.editor"
    private static let resultsAnchor = "cardio.results"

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
            .safeAreaInset(edge: .bottom, spacing: 0) { pinnedButtons }
            .toolbar { toolbar(proxy) }
        }
        .screenBackground()
        .navigationTitle("Workout in progress")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .task(id: timerKey) { await signalEnd() }
        .task { await model.followLog() }
        // An open screen of a running workout has its activity and its alert.
        .task(id: model.log != nil) {
            if model.log != nil { await workout?.sync(model.sessionId) }
        }
        // "Next" on the Lock Screen while the editor is open: what is done by now is read only.
        .onChange(of: model.log?.tracker) { lockDoneSteps() }
        .sensoryFeedback(.impact(weight: .medium), trigger: moves)
        .sensoryFeedback(.success, trigger: endSignals)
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

    private var isAlreadyFinished: Binding<Bool> {
        Binding(
            get: { model.alreadyFinished != nil },
            set: { if !$0 { model.alreadyFinished = nil } })
    }

    private var isBusy: Bool { model.isSending || discard.isRunning }

    // MARK: - Content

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
        } else if let log = model.log, log.cardio != nil {
            workout(log, proxy: proxy)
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

    @ViewBuilder private func workout(_ log: SessionLog, proxy: ScrollViewProxy) -> some View {
        let isSwim = log.cardio?.sport == "swim"
        Group {
            CardioHeader(log: log, togglePause: { togglePause() })
            notices(log)
            if isSwim {
                SwimCounterView(
                    counter: log.swim ?? SwimCounter(), saved: model.saved?.distanceM,
                    change: { change in
                        _ = model.edit {
                            var counter = $0.swim ?? SwimCounter()
                            change(&counter)
                            $0.swim = counter
                        }
                    },
                    use: { metres in
                        model.useAsResult(metres: metres)
                        resultsOpen = true
                        show(Self.resultsAnchor, at: .top, proxy)
                    })
            }
            steps(log, proxy: proxy)
                .id(Self.editorAnchor)
            CardioResultsCard(model: model, isOpen: $resultsOpen, save: { saveResults() })
                .id(Self.resultsAnchor)
            CardioChangesCard(
                changes: log.cardioChanges,
                add: { kind, text in
                    model.edit { $0.noteChange(kind, plannedExerciseId: nil, text: text) } == true
                },
                delete: { change in _ = model.edit { $0.removeDeviation(change.id) } })
            LoggerNotesCard(log: log, edit: { change in _ = model.edit { change(&$0.notes) } })
        }
        .disabled(isBusy)
        LoggerFinishPanel(
            step: $step, failure: model.failure, isSending: model.isSending, isDiscarding: discard.isRunning,
            finish: { finish(.completed, reason: nil) },
            endEarly: { finish(.incomplete, reason: $0) },
            discard: discard.ask,
            prompt: finishPrompt
        )
        .id(Self.finishAnchor)
        // What opens or is said here must not stay behind the tab bar or the pinned buttons.
        .onChange(of: step) { _, step in
            if step != nil { show(Self.finishAnchor, at: .bottom, proxy) }
        }
        .onChange(of: model.failure) { _, failure in
            if failure != nil { show(Self.finishAnchor, at: .bottom, proxy) }
        }
    }

    /// The question, and what would be lost by finishing now.
    private var finishPrompt: String {
        var parts = [CardioText.finishPrompt]
        if let editing, editing.draft.steps != editing.before { parts.append(CardioText.unsavedSteps) }
        if model.hasUnsavedResults { parts.append(CardioText.unsavedResults) }
        return parts.joined(separator: " ")
    }

    /// The part that depends on the steps: the editor, the step tracker or a swim's list.
    @ViewBuilder private func steps(_ log: SessionLog, proxy: ScrollViewProxy) -> some View {
        if let current = editing {
            CardioStepEditorView(
                model: model,
                editing: Binding(get: { editing ?? current }, set: { editing = $0 }),
                subtitle: subtitle(log),
                close: { editing = nil })
        } else if log.cardio?.sport == "swim" {
            VStack(alignment: .leading, spacing: 10) {
                PlanStepList(
                    tree: CardioPlan.tree(rows: log.cardioRows, names: log.cardio?.names ?? [:]),
                    distanceUnit: UnitFormat.displayDistanceUnit(sport: "swim", log.cardio?.distanceUnit ?? .km),
                    paceUnit: log.cardio?.paceUnit ?? .km, sport: "swim", color: WorkoutStyle.color("swim"))
                editButton(proxy)
            }
        } else if log.intervals.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(CardioText.noSteps)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                editButton(proxy)
            }
        } else {
            StepTrackerView(log: log, alertNote: workout?.alertNote, edit: { startEditing(proxy) })
        }
    }

    private func editButton(_ proxy: ScrollViewProxy) -> some View {
        Button {
            startEditing(proxy)
        } label: {
            Text("Edit")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.cardioEdit)
    }

    private func subtitle(_ log: SessionLog) -> String {
        let title = LoggerText.title(log.info)
        guard let info = log.info, let zone = info.timezone,
            let date = SessionText.cardioDateLabel(info.startedAt.date, timeZone: zone)
        else { return title }
        return "\(title) · \(date)"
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
            NoticeView(tone: .warning, text: CardioText.startedElsewhere)
                .accessibilityIdentifier(AccessibilityID.loggerElsewhere)
        }
    }

    // MARK: - Pinned buttons and menu

    /// Back and Start step / Next, above the tab bar. The content scrolls clear of them.
    @ViewBuilder private var pinnedButtons: some View {
        if editing == nil, model.unreadable == nil, !model.storageFailed, let log = model.log,
            log.cardio != nil, log.cardio?.sport != "swim", !log.intervals.isEmpty
        {
            HStack(spacing: 10) {
                Button {
                    move(.previous)
                } label: {
                    Text("Back")
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.foreground)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isBusy || !log.canMove(.previous))
                .opacity(log.canMove(.previous) ? 1 : 0.4)
                .frame(maxWidth: 120)
                .accessibilityIdentifier(AccessibilityID.cardioBack)
                Button {
                    move(.forward)
                } label: {
                    Text(nextTitle(log))
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Theme.primary, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isBusy || !log.canMove(.forward))
                .opacity(log.canMove(.forward) ? 1 : 0.4)
                .accessibilityIdentifier(AccessibilityID.cardioNext)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Theme.bg)
        }
    }

    private func nextTitle(_ log: SessionLog) -> String {
        if log.tracker == nil { return "Start step" }
        return log.cardio?.sport == "run" ? "Lap · next step" : "Next step"
    }

    @ToolbarContentBuilder private func toolbar(_ proxy: ScrollViewProxy) -> some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { Keyboard.hide() }
        }
        if let log = model.log, log.cardio != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit") { startEditing(proxy) }
                        .disabled(editing != nil)
                    Button(log.isPaused ? "Resume workout" : "Pause workout") { togglePause() }
                    Button("End early (incomplete)") {
                        Keyboard.hide()
                        step = .endEarly
                        // Also when the form is open already, further down.
                        show(Self.finishAnchor, at: .bottom, proxy)
                    }
                    Button("Discard workout", role: .destructive, action: discard.ask)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Workout options")
                }
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.loggerOptions)
            }
        }
    }

    /// A moment later, when what was just opened has its place.
    private func show(_ anchor: String, at point: UnitPoint, _ proxy: ScrollViewProxy) {
        Task { @MainActor in
            withAnimation { proxy.scrollTo(anchor, anchor: point) }
        }
    }

    // MARK: - Actions

    private func togglePause() {
        model.edit { $0.togglePause(now: Date()) }
    }

    private func move(_ direction: StepMove) {
        if model.move(direction) { moves += 1 }
    }

    private func startEditing(_ proxy: ScrollViewProxy) {
        guard editing == nil, let log = model.log, let cardio = log.cardio else { return }
        Keyboard.hide()
        let before = log.draftSteps
        let intervals = log.intervals
        let currentIndex: Int? = log.tracker == nil ? nil : log.currentStepIndex
        editing = Editing(
            before: before,
            draft: CardioDraft(
                details: PlanDetails(title: LoggerText.title(log.info), date: .epoch),
                sport: SessionSteps.sport(cardio.sport), steps: before.forEditing),
            intervals: intervals, currentIndex: currentIndex,
            locked: currentIndex.map {
                SessionSteps.lockedKeys(before, intervals: intervals, currentIndex: $0)
            } ?? [])
        show(Self.editorAnchor, at: .top, proxy)
    }

    /// The open editor after the step tracker moved on beside it.
    private func lockDoneSteps() {
        guard var current = editing, let log = model.log, log.tracker != nil else { return }
        let index = log.currentStepIndex
        let locked = SessionSteps.lockedKeys(current.before, intervals: current.intervals, currentIndex: index)
        current.draft.steps = SessionSteps.keepingDone(current.draft.steps, before: current.before, locked: locked)
        current.currentIndex = index
        current.locked = locked
        editing = current
    }

    // MARK: - The end of a timed step

    /// Changes with the step, its start and its length.
    private var timerKey: String {
        guard let log = model.log, let tracker = log.tracker else { return "" }
        let intervals = log.intervals
        let index = log.currentStepIndex
        guard intervals.indices.contains(index), let duration = intervals[index].durationS else { return "" }
        return "\(intervals[index].key)|\(tracker.since.date.timeIntervalSince1970)|\(duration)"
    }

    /// A haptic when the step's time is up, never late.
    private func signalEnd() async {
        let key = timerKey
        guard !key.isEmpty, key != playedEnd, let log = model.log, let tracker = log.tracker,
            let alarm = StepAlarm.forStep(
                log.intervals, index: log.currentStepIndex, since: tracker.since.date,
                distanceUnit: log.cardio?.distanceUnit ?? .km, sport: log.cardio?.sport)
        else { return }
        let wait = alarm.endsAt.timeIntervalSinceNow
        if wait > 0 {
            do {
                try await Task.sleep(for: .seconds(wait + 0.05))
            } catch {
                // Cancelled: another step is being timed.
                return
            }
        }
        if TimerEnd.shouldSignal(endsAt: alarm.endsAt, now: Date(), alreadyPlayed: false) { endSignals += 1 }
        playedEnd = key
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

    private func saveResults() {
        guard let dependencies = session.dependencies else { return }
        Keyboard.hide()
        Task {
            await model.saveResults(api: dependencies.api, changes: changes)
            if let status = model.resultsStatus {
                AccessibilityNotification.Announcement(status.text).post()
            }
        }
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
