import AdaptivKit
import Foundation
import Observation
import os

/// The strength logger of one running session: its log on this device, the live view it came from and
/// the one write that sends it. Every change is on disk at once; nothing is sent before Finish.
@MainActor
@Observable
final class StrengthLoggerModel {
    let sessionId: UUID
    private(set) var editor: SessionLogEditor?
    private(set) var live = RemoteState<LiveStrengthView>()
    /// A log was there and cannot be read: said before a new one is started.
    private(set) var unreadable: SessionLogStore.Unreadable?
    /// The stored log could not even be opened; it is left alone.
    private(set) var storageFailed = false
    /// Why the last Finish or End early did not happen.
    private(set) var failure: String?
    /// The session was finished with another outcome: said before the log is removed.
    var alreadyFinished: String?
    private(set) var isSending = false
    /// Why a set could not be ticked, by row.
    private(set) var rowErrors: [UUID: String] = [:]
    var choice: LoggerFocus.OpenChoice?
    private(set) var performanceFailed = false
    private var loadedPerformance: [UUID: ExercisePerformance] = [:]
    /// Exercises the picker added to the library after the view was read.
    private var addedToLibrary: [PickerExercise] = []

    @ObservationIgnored private let logs: SessionLogStore
    @ObservationIgnored private var requestedPerformance: Set<UUID> = []
    /// The refusal of `failure` is about the log, so a change of the log takes it away.
    @ObservationIgnored private var failureIsAboutLog = false
    @ObservationIgnored private let logger = Logger(subsystem: "Adaptiv", category: "session-log")

    init(sessionId: UUID, logs: SessionLogStore) {
        self.sessionId = sessionId
        self.logs = logs
    }

    var log: SessionLog? { editor?.log }
    var saveFailed: Bool { editor?.saveFailed == true }

    var planBlocks: [LivePlanBlock] { live.value?.planBlocks ?? [] }

    /// What the exercise picker offers from the library.
    var library: [PickerExercise] {
        let read = live.value?.library ?? []
        let known = Set(read.map(\.id))
        return read + addedToLibrary.filter { !known.contains($0.id) }
    }

    var performance: [UUID: ExercisePerformance] {
        loadedPerformance.merging(live.value?.performance ?? [:]) { _, fromView in fromView }
    }

    // MARK: - Loading

    /// What this device holds, which needs no server.
    func openStored() {
        guard editor == nil, unreadable == nil else { return }
        do {
            switch try logs.read(sessionId) {
            case .log(let log): editor = SessionLogEditor(store: logs, log: log)
            case .unreadable(let reason, _): unreadable = reason
            case .none: break
            }
            storageFailed = false
        } catch {
            logger.error("Reading a log failed: \(String(describing: type(of: error)), privacy: .public)")
            storageFailed = true
        }
    }

    /// - Returns: false when the server says that this session is no longer a running strength workout.
    func load(api: APIClient) async -> Bool {
        openStored()
        let request = live.begin()
        do {
            let data = try await api.read(ViewRequest<SessionViewData>.session(sessionId))
            try Task.checkCancellation()
            guard case .live(.strength(let view)) = data else { return false }
            live.succeed(view, request: request)
            openStored()
            if editor != nil {
                edit { $0.refresh(from: view) }
            } else if unreadable == nil, !storageFailed {
                create(from: view)
            }
        } catch {
            live.fail(UserFacingError(error), request: request)
        }
        await loadPerformance(api: api)
        return true
    }

    private func initialLog(_ view: LiveStrengthView) -> SessionLog {
        SessionLog.initial(ServerLogState(view), startedHere: logs.wasStartedHere(sessionId), now: Date())
    }

    private func create(from view: LiveStrengthView) {
        // Before the store is asked: what it calls back must not call it again.
        let new = initialLog(view)
        do {
            switch try logs.loadOrCreate(sessionId, now: Date(), make: { new }) {
            case .log(let log): editor = SessionLogEditor(store: logs, log: log)
            case .unreadable(let reason, _): unreadable = reason
            case .some(.none), nil: break
            }
        } catch {
            logger.error("Saving a new log failed: \(String(describing: type(of: error)), privacy: .public)")
            editor = SessionLogEditor(store: logs, log: new, saveFailed: true)
        }
    }

    /// After the athlete has been told that the old log cannot be read.
    func startNewLog() {
        guard let view = live.value, unreadable != nil else { return }
        var new = SessionLogEditor(store: logs, log: initialLog(view), saveFailed: true)
        new.edit(now: Date()) { _ in }
        editor = new
        unreadable = nil
    }

    /// Takes what was logged beside this screen, such as from the Lock Screen.
    func reloadLog() {
        guard let shown = editor else { return }
        var current = shown
        current.reload()
        // The screen's own edits come back with only the time of saving changed: nothing to draw again.
        var same = current.log
        same.savedAt = shown.log.savedAt
        if same != shown.log { editor = current }
    }

    /// Shows what is changed beside this screen while it is open: a button of the Live Activity, or a
    /// rest that ran out. Runs until cancelled. The screen's own edits change nothing.
    func followLog() async {
        let changes = logs.changes(of: sessionId)
        reloadLog()
        for await _ in changes {
            reloadLog()
        }
    }

    /// Earlier sets of exercises the view holds none for, such as one added during the workout. A
    /// failure is only said: logging goes on.
    func loadPerformance(api: APIClient) async {
        guard let log else { return }
        let missing = PreviousSets.missingIds(
            log.blocks.map(\.exerciseId), known: Set(performance.keys), requested: requestedPerformance)
        guard !missing.isEmpty else { return }
        let asked = Array(missing.prefix(50))
        requestedPerformance.formUnion(asked)
        do {
            let view = try await api.read(
                ViewRequest<PerformanceViewData>.performance(session: sessionId, exercises: asked))
            loadedPerformance.merge(view.performance) { _, new in new }
            performanceFailed = false
        } catch {
            requestedPerformance.subtract(asked)
            if UserFacingError(error) != nil { performanceFailed = true }
        }
    }

    // MARK: - Editing

    @discardableResult
    func edit<Result>(_ change: (inout SessionLog) -> Result) -> Result? {
        // Nothing is changed while the log is on its way: it would not be in what was sent.
        guard !isSending, var current = editor else { return nil }
        let before = current.log
        let result = current.edit(now: Date(), change)
        editor = current
        if failureIsAboutLog, current.log != before { failure = nil }
        return result
    }

    /// A typed value of a set.
    func patch(_ blockId: UUID, _ rowKey: UUID, _ change: (inout LogRow) -> Void) {
        rowErrors[rowKey] = nil
        edit { $0.patchRow(blockId, rowKey, change) }
    }

    /// The check of a set: logs an open row, unlogs a logged one.
    /// - Returns: why the set cannot be logged.
    @discardableResult
    func toggle(_ blockId: UUID, _ rowKey: UUID) -> String? {
        guard let row = log?.row(blockId, rowKey) else { return nil }
        if row.isLogged {
            edit { SetLogger.unlogSet(&$0, blockId: blockId, rowKey: rowKey) }
            return nil
        }
        let outcome = edit { SetLogger.logSet(&$0, blockId: blockId, rowKey: rowKey, now: Date()) }
        switch outcome {
        case .refused(let message):
            rowErrors[rowKey] = message
            return message
        case .logged(let logged):
            rowErrors[rowKey] = nil
            // The open card moves on to the next exercise.
            if logged.unitFinished { choice = nil }
        case .alreadyLogged, .notFound, nil:
            break
        }
        return nil
    }

    // MARK: - Changing the plan

    static let notReplaced = "Could not replace this exercise."
    private static let whileSending = "The workout is being sent, so nothing was changed. Try again afterwards."
    private static let notOpen = "The log of this workout is not open, so nothing was changed."

    /// Makes one change. A change that does not apply leaves the log as it was.
    /// - Returns: nil, or why nothing was changed.
    private func change(_ failure: String, _ body: (inout SessionLog) -> Bool) -> String? {
        guard let applied = edit(body) else { return isSending ? Self.whileSending : Self.notOpen }
        return applied ? nil : failure
    }

    /// For the updates of the log that say nothing: applied when the log differs.
    private func update(_ failure: String, _ body: (inout SessionLog) -> Void) -> String? {
        change(failure) { log in
            let before = log
            body(&log)
            return log != before
        }
    }

    private func latestNote(_ exerciseId: UUID) -> String {
        live.value?.exerciseNotes[exerciseId] ?? ""
    }

    private func keep(_ picked: [PickerExercise]) {
        for exercise in picked where !library.contains(where: { $0.id == exercise.id }) {
            addedToLibrary.append(exercise)
        }
    }

    func add(_ picked: [PickerExercise]) -> String? {
        keep(picked)
        let notes = Dictionary(picked.map { ($0.id, latestNote($0.id)) }, uniquingKeysWith: { first, _ in first })
        return update("Could not add the exercise.") { $0.addExercises(picked.map(LogExercise.init), notes: notes) }
    }

    func replace(_ blockId: UUID, with exercise: PickerExercise, reason: String) -> String? {
        keep([exercise])
        let note = latestNote(exercise.id)
        return change(Self.notReplaced) {
            $0.replaceExercise(blockId, with: LogExercise(exercise), reason: reason, note: note)
        }
    }

    func removeAdded(_ blockId: UUID) -> String? {
        change("Could not remove this exercise.") { $0.removeAddedBlock(blockId) }
    }

    func removePlanned(_ blockId: UUID, reason: String) -> String? {
        change("Could not remove this exercise.") { $0.removePlannedExercise(blockId, reason: reason) }
    }

    func removePlannedSet(_ blockId: UUID, _ rowKey: UUID, reason: String) -> String? {
        rowErrors[rowKey] = nil
        return change("Could not remove this set.") { $0.removePlannedSet(blockId, rowKey, reason: reason) }
    }

    func undoReplace(_ changeId: UUID) -> String? {
        change("Could not undo the replace.") { $0.undoReplace(changeId) }
    }

    func removeChange(_ changeId: UUID) -> String? {
        update("Could not delete this change.") { $0.removeDeviation(changeId) }
    }

    func noteChange(_ kind: DeviationKind, plannedExerciseId: UUID?, text: String) -> String? {
        change("Could not save the note.") {
            $0.noteChange(kind, plannedExerciseId: plannedExerciseId, text: text)
        }
    }

    func createSuperset(_ blockIds: [UUID]) -> String? {
        update("Could not create the superset.") { $0.createSuperset(blockIds) }
    }

    func removeFromSuperset(_ blockId: UUID) -> String? {
        update("Could not remove this exercise from the superset.") { $0.removeFromSuperset(blockId) }
    }

    func move(_ blockId: UUID, by direction: Int) -> String? {
        update("Could not move this exercise.") { $0.moveBlock(blockId, by: direction) }
    }

    // MARK: - Finishing

    /// Sends the whole log. Safe to repeat, so a failed try can be made again.
    /// The log stays here: the server gives the same answer for a session that was finished elsewhere and
    /// then stores nothing. `LeftoverLogNotice` removes it once the finished session is seen to hold it.
    /// - Returns: whether the session is finished.
    func finish(_ outcome: FinishOutcome, reason: String?, api: APIClient, changes: DataChanges) async -> Bool {
        guard !isSending, editor != nil else { return false }
        // A save that failed earlier is tried again first.
        if saveFailed { edit { _ in } }
        guard let log else { return false }
        failure = nil
        failureIsAboutLog = false

        let body: FinishBody
        do throws(SessionFinish.Refusal) {
            body = try SessionFinish.body(log, outcome: outcome, reason: reason)
        } catch {
            failure = error.message
            failureIsAboutLog = true
            return false
        }

        isSending = true
        defer { isSending = false }
        do throws(WriteFailure) {
            let result = try await api.finishSession(sessionId, body)
            logs.noteOver(sessionId)
            if let message = SessionFinish.alreadyFinished(sent: outcome, stored: result.status) {
                alreadyFinished = message
                return false
            }
            changes.changed()
            return true
        } catch {
            failure = SessionFinish.failureMessage(error)
            // The session may be finished or gone: the running workout is read again.
            if error.requiresReload { changes.changed() }
            return false
        }
    }

    /// The athlete has read that the session was finished before.
    func dropLog(changes: DataChanges) {
        logs.finished(sessionId)
        changes.changed()
    }
}
