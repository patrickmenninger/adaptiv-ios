import AdaptivKit
import SwiftUI

/// The web app's cardio builder: a new workout on one or several days, or a planned one edited.
struct CardioBuilderScreen: View {
    private struct MovementTarget: Identifiable {
        /// The step's key.
        let id: UUID
        /// "Step 1", for the picker's title.
        let label: String
    }

    static let emptyRepeatMessage =
        "A repeat needs at least one step. Add a step to each empty repeat, or remove it, then save again."

    @Environment(SessionModel.self) private var session
    @State private var model: BuilderModel<CardioDraft>
    @State private var cards = StepCards()
    /// A save was refused, so an empty repeat is shown as an error.
    @State private var isRefused = false
    @State private var movement: MovementTarget?
    // Kept while the builder is open, so that the database is asked for once.
    @State private var catalog = RemoteViewModel<CatalogViewData>()
    /// The type chosen for a new workout.
    @State private var chosenSport: Sport

    init(model: BuilderModel<CardioDraft>) {
        _model = State(initialValue: model)
        // Before anything is loaded, the draft has the chosen sport.
        _chosenSport = State(initialValue: model.draft.sport)
    }

    var body: some View {
        BuilderShell(
            model: model, title: title, sport: sport,
            blocked: {
                model.draft.hasEmptyRepeat ? PlanSaveModel.Failure(message: Self.emptyRepeatMessage) : nil
            },
            refused: {
                isRefused = true
                cards.openAll(model.draft.steps)
            }
        ) {
            steps
        }
        .sheet(item: $movement) { target in
            picker(target)
        }
    }

    private var title: String {
        // As the web app, after the type that was chosen, also when the sport is changed.
        switch model.target {
        case .edit, .editTemplate: return "Edit workout"
        case .create, .createTemplate: return "New \(chosenSport.rawValue) workout"
        case .adhoc: return "Start \(chosenSport.rawValue) workout"
        }
    }

    private var sport: Binding<Sport> {
        Binding(
            get: { model.draft.sport },
            set: { model.draft.setSport($0, unit: model.units?.distance ?? .km) })
    }

    @ViewBuilder private var steps: some View {
        if let units = model.units {
            CardioStepsEditor(
                draft: $model.draft, cards: $cards, units: units, showsEmptyRepeatError: isRefused,
                movementName: { model.exercise($0)?.name ?? "Unknown exercise" },
                chooseMovement: { key, label in
                    Keyboard.hide()
                    movement = MovementTarget(id: key, label: label)
                })
        }
    }

    private func picker(_ target: MovementTarget) -> some View {
        ExercisePickerSheet(
            library: model.library, catalog: catalog,
            loadCatalog: { await session.loadCatalog(into: catalog) },
            add: { picked in
                model.addToLibrary(picked)
                if let row = picked.first, var step = model.draft.step(target.id) {
                    step.exerciseId = row.id
                    model.draft.update(step)
                }
            },
            isSingle: true, title: "Exercise for \(target.label)")
    }
}
