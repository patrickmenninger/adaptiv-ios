import AdaptivKit
import Foundation
import Observation
import os

/// One running cardio session: its log on this device, the live view it came from and the writes that send
/// it. Steps, notes and changes are on disk at once; nothing but the results is sent before Finish.
@MainActor
@Observable
final class CardioSessionModel {
    /// What the last Save results did.
    enum ResultsStatus: Equatable {
        case saved
        case failed(String)

        var text: String {
            switch self {
            case .saved: CardioText.resultsSaved
            case .failed(let message): message
            }
        }
    }

    let sessionId: UUID
    private(set) var editor: SessionLogEditor?
    private(set) var live = RemoteState<LiveCardioView>()
    /// A log was there and cannot be read: said before a new one is started.
    private(set) var unreadable: SessionLogStore.Unreadable?
    /// The stored log could not even be opened; it is left alone.
    private(set) var storageFailed = false
    /// Why the last Finish or End early did not happen.
    private(set) var failure: String?
    /// The session was finished with another outcome: said before the log is removed.
    var alreadyFinished: String?
    private(set) var isSending = false
    private(set) var isSavingResults = false
    private(set) var resultsStatus: ResultsStatus?
    /// The results this screen saved, until the view that holds them is loaded.
    private var savedResults: CardioResults?
    /// Exercises the picker added to the library after the view was read.
    private var addedToLibrary: [PickerExercise] = []

    @ObservationIgnored private let logs: SessionLogStore
    /// The refusal of `failure` is about the log, so a change of the log takes it away.
    @ObservationIgnored private var failureIsAboutLog = false
    @ObservationIgnored private let logger = Logger(subsystem: "Adaptiv", category: "session-log")

    init(sessionId: UUID, logs: SessionLogStore) {
        self.sessionId = sessionId
        self.logs = logs
    }

    var log: SessionLog? { editor?.log }
    var saveFailed: Bool { editor?.saveFailed == true }

    /// What the exercise picker offers from the library.
    var library: [PickerExercise] {
        let read = live.value?.library ?? []
        let known = Set(read.map(\.id))
        return read + addedToLibrary.filter { !known.contains($0.id) }
    }

    func addToLibrary(_ picked: [PickerExercise]) {
        for exercise in picked where !library.contains(where: { $0.id == exercise.id }) {
            addedToLibrary.append(exercise)
        }
    }

    /// An exercise's name, also of one that was added here.
    func exerciseName(_ id: UUID) -> String {
        library.first { $0.id == id }?.name ?? log?.cardio?.names[id] ?? "Unknown exercise"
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

    /// - Returns: false when the server says that this session is no longer a running cardio workout.
    func load(api: APIClient) async -> Bool {
        openStored()
        let request = live.begin()
        do {
            let data = try await api.read(ViewRequest<SessionViewData>.session(sessionId))
            try Task.checkCancellation()
            guard case .live(.cardio(let view)) = data else { return false }
            live.succeed(view, request: request)
            savedResults = nil
            openStored()
            if editor != nil {
                edit { $0.refresh(from: view) }
            } else if unreadable == nil, !storageFailed {
                create(from: view)
            }
        } catch {
            live.fail(UserFacingError(error), request: request)
        }
        return true
    }

    private func initialLog(_ view: LiveCardioView) -> SessionLog {
        SessionLog.initial(ServerLogState(view), startedHere: logs.wasStartedHere(sessionId), now: Date())
    }

    private func create(from view: LiveCardioView) {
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

    /// Takes what was recorded beside this screen, such as from the Lock Screen.
    func reloadLog() {
        guard let shown = editor else { return }
        var current = shown
        current.reload()
        // The screen's own edits come back with only the time of saving changed: nothing to draw again.
        var same = current.log
        same.savedAt = shown.log.savedAt
        if same != shown.log { editor = current }
    }

    /// Shows what is changed beside this screen while it is open, such as by a button of the Live Activity.
    /// Runs until cancelled. The screen's own edits change nothing.
    func followLog() async {
        let changes = logs.changes(of: sessionId)
        reloadLog()
        for await _ in changes {
            reloadLog()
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

    /// Back, or Start step and Next.
    func move(_ move: StepMove) -> Bool {
        edit { $0.moveStep(move, now: Date()) } == true
    }

    /// - Returns: nil, or why the steps were not changed.
    func applyStepEdit(before: [DraftStep], after: [DraftStep], reason: String?) -> String? {
        let used = Set((after + after.flatMap(\.children)).compactMap(\.exerciseId))
        let names = Dictionary(
            library.filter { used.contains($0.id) }.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let problem = edit { (log: inout SessionLog) -> String? in
            do throws(StepProblems) {
                try log.applyStepEdit(before: before, after: after, reason: reason, now: Date(), names: names)
                return nil
            } catch {
                return error.lines.joined(separator: " ")
            }
        }
        switch problem {
        case .some(let message): return message
        case nil:
            return isSending
                ? "The workout is being sent, so nothing was changed. Try again afterwards."
                : "The log of this workout is not open, so nothing was changed."
        }
    }

    // MARK: - Results

    private var resultsDistanceUnit: DistanceUnit {
        live.value?.units.distance ?? log?.cardio?.distanceUnit ?? .km
    }

    var resultsUnit: LengthUnit {
        CardioResultsForm.lengthUnit(sport: log?.cardio?.sport, distanceUnit: resultsDistanceUnit)
    }

    var saved: CardioResults? { savedResults ?? live.value?.results }

    private var savedForm: CardioResultsForm {
        CardioResultsForm(saved, sport: log?.cardio?.sport, distanceUnit: resultsDistanceUnit)
    }

    /// What the fields show: what was typed and not saved, else what is saved.
    var resultsForm: CardioResultsForm { log?.resultsDraft ?? savedForm }

    var hasUnsavedResults: Bool {
        guard let draft = log?.resultsDraft else { return false }
        return draft != savedForm
    }

    func setResults(_ form: CardioResultsForm) {
        guard form != resultsForm else { return }
        resultsStatus = nil
        edit { $0.resultsDraft = form }
    }

    /// The counted distance into the other saved values.
    func useAsResult(metres: Double) {
        var form = savedForm
        form.distance = UnitFormat.distanceInputValue(metres, resultsUnit)
        resultsStatus = nil
        edit { $0.resultsDraft = form }
    }

    /// The write replaces every field, so it needs the saved ones to have been read.
    var canSaveResults: Bool { live.value != nil }

    func saveResults(api: APIClient, changes: DataChanges) async {
        guard !isSavingResults, !isSending, canSaveResults else { return }
        let form = resultsForm
        let results: CardioResults
        do throws(CardioResultsForm.Problem) {
            results = try form.results(unit: resultsUnit)
        } catch {
            resultsStatus = .failed(error.message)
            return
        }
        isSavingResults = true
        defer { isSavingResults = false }
        resultsStatus = nil
        do throws(WriteFailure) {
            _ = try await api.saveCardioResults(sessionId, results)
            savedResults = results
            // What was typed meanwhile stays.
            edit { if $0.resultsDraft == form { $0.resultsDraft = nil } }
            resultsStatus = .saved
            changes.changed()
        } catch {
            let message =
                switch error {
                case .notSent(.some(.encoding)): error.userFacingError.message
                case .notSent, .uncertain: CardioText.resultsUnreachable
                case .refused(let message, _, _): message ?? error.userFacingError.message
                case .conflict, .gone, .signedOut: error.userFacingError.message
                }
            resultsStatus = .failed(message)
            if error.requiresReload { changes.changed() }
        }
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
