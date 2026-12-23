import AdaptivKit
import Observation
import SwiftUI

/// What is open on the logger to change the workout: a sheet, one inline reason form, a question, the
/// reorder list. The changes themselves are the model's; nothing here outlives the screen.
@MainActor
@Observable
final class LoggerEdits {
    enum Sheet: Identifiable, Equatable {
        case add, superset, note
        case replace(UUID)
        case rest(UUID)

        var id: String {
            switch self {
            case .add: "add"
            case .superset: "superset"
            case .note: "note"
            case .replace(let block): "replace.\(block.uuidString)"
            case .rest(let block): "rest.\(block.uuidString)"
            }
        }
    }

    /// An inline "why" form.
    enum Form: Equatable {
        case replace(block: UUID, with: PickerExercise)
        case removeExercise(block: UUID)
        case removeSet(block: UUID, row: UUID)

        var blockId: UUID {
            switch self {
            case .replace(let block, _), .removeExercise(let block), .removeSet(let block, _): block
            }
        }
    }

    enum Question: Equatable {
        case removeExercise(UUID)
        case undoReplace(UUID)
    }

    /// "Note a change from the plan", as typed. It stays when the sheet is closed.
    struct NoteDraft: Equatable {
        var kind = DeviationKind.noteKinds.first ?? .other
        var plannedExerciseId: UUID?
        var text = ""
    }

    var sheet: Sheet?
    private(set) var form: Form?
    var reason = "" {
        didSet { if reason != oldValue { formError = nil } }
    }
    private(set) var formError: String?
    var question: Question?
    var isReordering = false
    /// A change that was not made, said in an alert.
    var problem: String?
    var note = NoteDraft()
    private(set) var noteError: String?

    @ObservationIgnored private let model: StrengthLoggerModel

    init(model: StrengthLoggerModel) {
        self.model = model
    }

    // MARK: - Exercises

    func add(_ picked: [PickerExercise]) {
        problem = model.add(picked)
    }

    /// An added exercise is replaced at once, a planned one asks why first.
    func picked(_ exercise: PickerExercise, toReplace blockId: UUID) {
        guard let block = model.log?.block(blockId) else {
            problem = StrengthLoggerModel.notReplaced
            return
        }
        if block.plannedExerciseId == nil {
            problem = model.replace(blockId, with: exercise, reason: "")
        } else {
            open(.replace(block: blockId, with: exercise))
        }
    }

    func askRemove(_ block: LogBlock) {
        if block.plannedExerciseId == nil {
            question = .removeExercise(block.id)
        } else {
            open(.removeExercise(block: block.id))
        }
    }

    func removeAdded(_ blockId: UUID) {
        problem = model.removeAdded(blockId)
    }

    /// Takes back a removal or a note. A replacement with logged sets is asked about first.
    func delete(_ change: LogChange) {
        if !change.isReplacement {
            problem = model.removeChange(change.id)
        } else if change.replacementLoggedSets > 0 {
            question = .undoReplace(change.id)
        } else {
            undoReplace(change.id)
        }
    }

    func undoReplace(_ changeId: UUID) {
        problem = model.undoReplace(changeId)
    }

    // MARK: - The inline form

    func open(_ form: Form) {
        Keyboard.hide()
        self.form = form
        reason = ""
        formError = nil
    }

    func cancelForm() {
        form = nil
        reason = ""
        formError = nil
    }

    /// The text stays when the change is not made.
    func submitForm() {
        guard let form else { return }
        do throws(DeviationRules.ReasonProblem) {
            _ = try DeviationRules.requiredReason(reason)
        } catch {
            fail(error.message)
            return
        }
        let refused =
            switch form {
            case .replace(let block, let exercise): model.replace(block, with: exercise, reason: reason)
            case .removeExercise(let block): model.removePlanned(block, reason: reason)
            case .removeSet(let block, let row): model.removePlannedSet(block, row, reason: reason)
            }
        if let refused {
            fail(refused)
        } else {
            Keyboard.hide()
            cancelForm()
        }
    }

    private func fail(_ message: String) {
        formError = message
        AccessibilityNotification.Announcement(message).post()
    }

    // MARK: - Supersets and notes

    func createSuperset(_ blockIds: [UUID]) {
        sheet = nil
        problem = model.createSuperset(blockIds)
    }

    func noteChanged() {
        noteError = nil
    }

    func saveNote() {
        do throws(DeviationRules.ReasonProblem) {
            _ = try DeviationRules.requiredNote(note.text)
        } catch {
            noteError = error.message
            AccessibilityNotification.Announcement(error.message).post()
            return
        }
        if let refused = model.noteChange(note.kind, plannedExerciseId: note.plannedExerciseId, text: note.text) {
            noteError = refused
            return
        }
        note = NoteDraft()
        noteError = nil
        sheet = nil
    }
}
