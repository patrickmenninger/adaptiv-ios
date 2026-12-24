import AdaptivKit
import SwiftUI

/// The logger's sheets and questions for changing the workout.
struct LoggerPresentations: ViewModifier {
    let model: StrengthLoggerModel
    @Bindable var edits: LoggerEdits

    // Not private: a private property would make the memberwise initializer private.
    @Environment(SessionModel.self) var session
    // Kept while the logger is open, so that the database is asked for once.
    @State var catalog = RemoteViewModel<CatalogViewData>()

    func body(content: Content) -> some View {
        content
            .sheet(item: sheets) { view($0) }
            .popup(
                isPresented: isResting, title: restTitle,
                subtitle: "Applies to the next sets of this exercise. Stays on this device."
            ) {
                restCard
            }
            .alert(questionText, isPresented: isAsking, presenting: edits.question) { question in
                switch question {
                case .removeExercise(let block):
                    Button("Remove", role: .destructive) { edits.removeAdded(block) }
                case .undoReplace(let change):
                    Button("Undo replace", role: .destructive) { edits.undoReplace(change) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Not changed", isPresented: hasProblem) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(edits.problem ?? "")
            }
    }

    /// The sheets: rest is a popup of its own.
    private var sheets: Binding<LoggerEdits.Sheet?> {
        Binding(
            get: { () -> LoggerEdits.Sheet? in
                if case .rest? = edits.sheet { return nil }
                return edits.sheet
            },
            set: { edits.sheet = $0 })
    }

    private var resting: UUID? {
        if case .rest(let blockId)? = edits.sheet { blockId } else { nil }
    }

    private var isResting: Binding<Bool> {
        Binding(get: { resting != nil }, set: { if !$0, resting != nil { edits.sheet = nil } })
    }

    private var restTitle: String {
        guard let log = model.log, let resting else { return "" }
        return "Rest · \(log.blockName(resting))"
    }

    @ViewBuilder private var restCard: some View {
        if let log = model.log, let resting, let block = log.block(resting) {
            RestCard(seconds: log.restSeconds(block)) { seconds in
                _ = model.edit { $0.setRest(resting, seconds: seconds) }
            }
        }
    }

    private var isAsking: Binding<Bool> {
        Binding(get: { edits.question != nil }, set: { if !$0 { edits.question = nil } })
    }

    private var hasProblem: Binding<Bool> {
        Binding(get: { edits.problem != nil }, set: { if !$0 { edits.problem = nil } })
    }

    private var questionText: String {
        guard let log = model.log else { return "" }
        switch edits.question {
        case .removeExercise(let blockId):
            let logged = log.block(blockId)?.rows.filter(\.isLogged).count ?? 0
            return LoggerText.removeQuestion(log.blockName(blockId), loggedSets: logged)
        case .undoReplace(let changeId):
            let change = log.changes.first { $0.id == changeId }
            return LoggerText.undoReplaceQuestion(
                change?.replacement ?? "another exercise", loggedSets: change?.replacementLoggedSets ?? 0)
        case nil:
            return ""
        }
    }

    @ViewBuilder private func view(_ sheet: LoggerEdits.Sheet) -> some View {
        switch sheet {
        case .add:
            picker(add: { edits.add($0) })
        case .replace(let blockId):
            picker(
                add: { if let exercise = $0.first { edits.picked(exercise, toReplace: blockId) } },
                isSingle: true, title: "Replace \(model.log?.blockName(blockId) ?? "exercise")",
                excluded: model.log?.block(blockId)?.exerciseId)
        case .superset:
            if let log = model.log {
                LoggerSupersetSheet(log: log) { edits.createSuperset($0) }
            }
        case .note:
            if let log = model.log {
                LoggerNoteSheet(edits: edits, log: log)
            }
        // Shown as a popup.
        case .rest:
            EmptyView()
        }
    }

    private func picker(
        add: @escaping @MainActor ([PickerExercise]) -> Void, isSingle: Bool = false,
        title: String = "Add exercises", excluded: UUID? = nil
    ) -> some View {
        ExercisePickerSheet(
            library: model.library, catalog: catalog,
            loadCatalog: { await session.loadCatalog(into: catalog) },
            add: add, isSingle: isSingle, title: title, excluded: excluded)
    }
}
