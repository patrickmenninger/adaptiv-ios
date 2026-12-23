import AdaptivKit
import Foundation
import Observation
import UIKit

/// What the results card edits: a running session's log, or a finished session.
@MainActor
protocol CardioResultsEditing: AnyObject, Sendable {
    var resultsForm: CardioResultsForm { get }
    var resultsUnit: LengthUnit { get }
    var resultsStatus: CardioSessionModel.ResultsStatus? { get }
    var isSavingResults: Bool { get }
    var canSaveResults: Bool { get }
    func setResults(_ form: CardioResultsForm)
}

extension CardioSessionModel: CardioResultsEditing {}

/// What was typed on finished workouts and may not be saved yet. Held beside the signed-in tabs, so
/// that leaving a page loses nothing, and only in memory (rule P34-2): signing out or the app being
/// ended drops it.
@MainActor
@Observable
final class FinishedEdits {
    /// Taken before a page is asked for: an answer older than a save here is not applied.
    struct Marks {
        let notes: Int?
        let results: Int?
    }

    private var noteModels: [UUID: FinishedNotesModel] = [:]
    private var resultModels: [UUID: FinishedResultsModel] = [:]

    func notes(_ id: UUID) -> FinishedNotesModel? { noteModels[id] }
    func results(_ id: UUID) -> FinishedResultsModel? { resultModels[id] }

    func marks(_ id: UUID) -> Marks {
        Marks(notes: noteModels[id]?.autosave.mark, results: resultModels[id]?.mark)
    }

    func loaded(_ id: UUID, _ actions: FinishedActions, since: Marks, api: APIClient, changes: DataChanges) {
        if let model = noteModels[id] {
            if let mark = since.notes { model.loaded(actions.notes, since: mark) }
        } else {
            noteModels[id] = FinishedNotesModel(sessionId: id, notes: actions.notes, api: api, changes: changes)
        }
        guard let results = actions.results else {
            resultModels[id] = nil
            return
        }
        if let model = resultModels[id] {
            if let mark = since.results { model.loaded(results, since: mark) }
        } else {
            resultModels[id] = FinishedResultsModel(sessionId: id, values: results)
        }
    }

    /// Sends what is still unsaved, such as when the app is left.
    func flush() {
        for model in noteModels.values { model.flush() }
    }
}

/// The notes of one finished workout, saved as they are changed.
@MainActor
@Observable
final class FinishedNotesModel {
    private(set) var autosave: NotesAutosave

    @ObservationIgnored private let sessionId: UUID
    @ObservationIgnored private let api: APIClient
    @ObservationIgnored private let changes: DataChanges
    /// Runs while text is being typed.
    @ObservationIgnored private var pause: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?

    init(sessionId: UUID, notes: SessionNotesInput, api: APIClient, changes: DataChanges) {
        self.sessionId = sessionId
        autosave = NotesAutosave(notes)
        self.api = api
        self.changes = changes
    }

    /// A choice is saved at once, text after a pause.
    func edit(_ change: (inout SessionNotesInput) -> Void) {
        var next = autosave.value
        change(&next)
        guard next != autosave.value else { return }
        var choices = next
        choices.notes = autosave.value.notes
        let isText = choices == autosave.value
        autosave.edit(next)
        pause?.cancel()
        pause = nil
        guard isText else {
            send()
            return
        }
        pause = Task {
            do {
                try await Task.sleep(for: .milliseconds(800))
            } catch {
                return
            }
            // A later keystroke cancels this one and starts its own.
            guard !Task.isCancelled else { return }
            self.pause = nil
            self.send()
        }
    }

    /// Without waiting for the pause: the field or the page is left.
    func flush() {
        pause?.cancel()
        pause = nil
        send()
    }

    func loaded(_ notes: SessionNotesInput, since mark: Int) {
        autosave.loaded(notes, since: mark)
    }

    private func send() {
        guard saving == nil, let first = autosave.begin() else { return }
        // So that a save begun as the app is left still arrives.
        let time = BackgroundTime()
        saving = Task {
            var next: SessionNotesInput? = first
            while let notes = next {
                do throws(WriteFailure) {
                    _ = try await api.saveSessionNotes(sessionId, notes)
                    autosave.succeeded()
                    changes.changed()
                } catch {
                    autosave.failed(Self.message(error))
                    if error.requiresReload { changes.changed() }
                    break
                }
                // Text still being typed is sent after its pause.
                next = pause == nil ? autosave.begin() : nil
            }
            saving = nil
            time.end()
        }
    }

    private static func message(_ error: WriteFailure) -> String {
        switch error {
        case .notSent(.some(.encoding)): error.userFacingError.message
        case .notSent, .uncertain:
            "The server could not be reached. What you typed is kept here; try again."
        case .refused(let message, _, _): message ?? error.userFacingError.message
        case .conflict, .gone, .signedOut: error.userFacingError.message
        }
    }
}

/// The hand-typed results of one finished cardio workout.
@MainActor
@Observable
final class FinishedResultsModel: CardioResultsEditing {
    private(set) var saved: CardioResults?
    private(set) var resultsStatus: CardioSessionModel.ResultsStatus?
    private(set) var isSavingResults = false
    /// Moves with every save.
    private(set) var mark = 0
    /// What was typed and not saved.
    private var draft: CardioResultsForm?
    private var sport: String?
    private var distanceUnit: DistanceUnit

    @ObservationIgnored private let sessionId: UUID

    init(sessionId: UUID, values: FinishedActions.Results) {
        self.sessionId = sessionId
        saved = values.saved
        sport = values.sport
        distanceUnit = values.distanceUnit
    }

    var resultsUnit: LengthUnit { CardioResultsForm.lengthUnit(sport: sport, distanceUnit: distanceUnit) }
    var resultsForm: CardioResultsForm { draft ?? savedForm }
    var canSaveResults: Bool { true }

    private var savedForm: CardioResultsForm {
        CardioResultsForm(saved, sport: sport, distanceUnit: distanceUnit)
    }

    func setResults(_ form: CardioResultsForm) {
        guard form != resultsForm else { return }
        resultsStatus = nil
        draft = form
    }

    /// A fresh answer. What was typed stays on top of it.
    func loaded(_ values: FinishedActions.Results, since: Int) {
        guard !isSavingResults, since == mark else { return }
        saved = values.saved
        sport = values.sport
        distanceUnit = values.distanceUnit
    }

    func save(api: APIClient, changes: DataChanges) async {
        guard !isSavingResults else { return }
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
            saved = results
            mark += 1
            // What was typed meanwhile stays.
            if draft == form { draft = nil }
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
}

/// Asks iOS for a little time to finish a request when the app goes to the background.
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
