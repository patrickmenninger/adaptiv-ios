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
    @State private var tab = LiveTab.workout
    @State private var isChoosing = false
    @State private var exerciseProblem: String?
    // Kept while the screen is open, so that the database is asked for once.
    @State private var catalog = RemoteViewModel<CatalogViewData>()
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

    private static let resultsAnchor = "cardio.results"

    private var type: String { model.log?.cardio?.sport ?? "other" }

    var body: some View {
        let log = model.unreadable == nil && !model.storageFailed && model.log?.cardio != nil ? model.log : nil
        LiveCard(
            type: type, title: LoggerText.title(log?.info), date: log.flatMap(LoggerText.date),
            isPaused: log?.isPaused == true, togglePause: log == nil ? nil : { togglePause() },
            finish: {
                Keyboard.hide()
                step = .confirm
            }, isBusy: isBusy, tab: $tab, refresh: refresh
        ) {
            options
        } stats: {
            if let log { stats(log) }
        } page: { proxy in
            content(proxy)
        } bottom: {
            stepBar
        }
        .finishPopup(step: $step) {
            LoggerFinishPanel(
                step: $step, failure: model.failure, isSending: model.isSending, isDiscarding: discard.isRunning,
                finish: { finish(.completed, reason: nil) }, endEarly: { finish(.incomplete, reason: $0) },
                discard: discard.ask, prompt: finishPrompt)
        }
        .fullScreenCover(isPresented: editorIsOpen) { editor }
        .fullScreenCover(isPresented: $isChoosing) { picker }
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
        VStack(alignment: .leading, spacing: 0) {
            notices(log)
            if let exerciseProblem { NoticeView(tone: .error, text: exerciseProblem) }
            switch tab {
            case .workout:
                steps(log)
                if log.cardio?.sport == "swim" { swimCounter(log) }
            case .notes:
                LoggerNotesCard(log: log, edit: { change in _ = model.edit { change(&$0.notes) } })
                CardioResultsCard(model: model, isOpen: $resultsOpen, save: { saveResults() })
                    .id(Self.resultsAnchor)
                    .padding(.top, 24)
                CardioChangesCard(
                    changes: log.cardioChanges,
                    add: { kind, text in
                        model.edit { $0.noteChange(kind, plannedExerciseId: nil, text: text) } == true
                    },
                    delete: { change in _ = model.edit { $0.removeDeviation(change.id) } })
                .padding(.top, 12)
            }
        }
        .padding(.top, 8)
        .disabled(isBusy)
        .onChange(of: resultsOpen) {
            if resultsOpen, tab == .notes { show(Self.resultsAnchor, at: .top, proxy) }
        }
    }

    private func swimCounter(_ log: SessionLog) -> some View {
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
                tab = .notes
                resultsOpen = true
            }
        )
        .padding(.top, 16)
    }

    private func stats(_ log: SessionLog) -> some View {
        let intervals = log.intervals
        return HStack(alignment: .top) {
            ElapsedStat(log: log)
            Spacer()
            if intervals.isEmpty {
                Stat(value: "–", label: "steps")
            } else {
                Stat(
                    value: "\(log.tracker == nil ? 0 : min(log.currentStepIndex, intervals.count))",
                    unit: "/ \(intervals.count)", label: "steps done")
                .accessibilityIdentifier(AccessibilityID.cardioStep)
            }
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let left = log.stepSecondsLeft(now: context.date) {
                    Stat(value: SessionClock.clock(left), label: "time left")
                } else {
                    Stat(value: log.plannedText, label: "planned")
                }
            }
            .monospacedDigit()
        }
        .padding(.trailing, 10)
    }

    /// The question, and what would be lost by finishing now.
    private var finishPrompt: String {
        var parts = [CardioText.finishPrompt]
        if let editing, editing.draft.steps != editing.before { parts.append(CardioText.unsavedSteps) }
        if model.hasUnsavedResults { parts.append(CardioText.unsavedResults) }
        return parts.joined(separator: " ")
    }

    @ViewBuilder private func steps(_ log: SessionLog) -> some View {
        if log.intervals.isEmpty {
            EmptyPart(title: "No steps") {
                Text(CardioText.noSteps).font(.dm(15)).foregroundStyle(Theme.muted)
                Button("Add steps") { startEditing() }
                    .font(.dm(15, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.cardioEdit)
            }
        } else {
            StepTrackerView(
                log: log, last: model.live.value?.lastSteps ?? [:], edit: { startEditing() },
                chooseExercise: canChooseExercise(log) ? { isChoosing = true } : nil)
        }
    }

    // MARK: - Changing the steps

    private var editorIsOpen: Binding<Bool> {
        Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })
    }

    @ViewBuilder private var editor: some View {
        if let current = editing, let log = model.log {
            CardioStepEditorView(
                model: model, editing: Binding(get: { editing ?? current }, set: { editing = $0 }),
                subtitle: subtitle(log), close: { editing = nil })
        }
    }

    private func canChooseExercise(_ log: SessionLog) -> Bool {
        let intervals = log.intervals
        guard log.cardio?.sport == "other", intervals.indices.contains(log.currentStepIndex) else { return false }
        return intervals[log.currentStepIndex].stepType == "active"
    }

    /// For the current step, and with it the same step of the rounds to come.
    private var picker: some View {
        ExercisePickerSheet(
            library: model.library, catalog: catalog,
            loadCatalog: { await session.loadCatalog(into: catalog) },
            add: { picked in
                model.addToLibrary(picked)
                guard let row = picked.first, let log = model.log,
                    log.intervals.indices.contains(log.currentStepIndex),
                    let key = UUID(uuidString: String(log.intervals[log.currentStepIndex].key.prefix(36)))
                else { return }
                let before = log.draftSteps
                exerciseProblem = model.applyStepEdit(
                    before: before, after: before.choosing(row.id, for: key), reason: "Chose \(row.name)")
            },
            isSingle: true, title: "Choose exercise")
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

    // MARK: - The bar at the bottom and the menu

    /// What comes next, back, and Start or Next.
    @ViewBuilder private var stepBar: some View {
        if model.unreadable == nil, !model.storageFailed, let log = model.log, let cardio = log.cardio,
            !log.intervals.isEmpty
        {
            let intervals = log.intervals
            let next = log.currentStepIndex + (log.tracker == nil ? 0 : 1)
            LiveBar(note: log.tracker == nil ? nil : workout?.alertNote) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(log.tracker == nil ? "First" : "Next").font(.dm(13)).opacity(0.7)
                    Text(
                        intervals.indices.contains(next)
                            ? [
                                LiveSteps.shortName(intervals[next]),
                                LiveSteps.shortLength(intervals[next], unit: cardio.distanceUnit, sport: cardio.sport),
                            ].filter { !$0.isEmpty }.joined(separator: ", ") : "Finish"
                    )
                    .font(.dm(16, .semibold))
                    .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if log.canMove(.previous) {
                    Button { move(.previous) } label: {
                        Icon.chevronLeft.view(22).frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Back one step")
                    .accessibilityIdentifier(AccessibilityID.cardioBack)
                }
                if log.canMove(.forward) {
                    LiveBarButton(
                        title: log.tracker == nil ? "Start" : "Next",
                        label: log.tracker == nil ? "Start the first step" : "Next step",
                        identifier: AccessibilityID.cardioNext, isMain: true
                    ) { move(.forward) }
                }
            }
            .disabled(isBusy)
        }
    }

    @ViewBuilder private var options: some View {
        Button("Change the steps") { startEditing() }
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

    // MARK: - Actions

    private func togglePause() {
        model.edit { $0.togglePause(now: Date()) }
    }

    private func move(_ direction: StepMove) {
        if model.move(direction) { moves += 1 }
    }

    private func startEditing() {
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
                step = nil
                RecordWatch.shared.finished(model.sessionId)
                ended()
            } else if let failure = model.failure {
                AccessibilityNotification.Announcement(failure).post()
            }
        }
    }
}
