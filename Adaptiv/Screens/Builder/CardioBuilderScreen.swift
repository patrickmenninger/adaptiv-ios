import AdaptivKit
import SwiftUI

/// A run, ride, swim or other cardio workout: a new general one, one planned on a day, an edit, or one
/// started at once.
struct CardioBuilderScreen: View {
    private struct MovementTarget: Identifiable {
        /// The step's key.
        let id: UUID
        let name: String
    }

    private static let emptyRepeatMessage =
        "A repeat needs at least one step. Add a step to each empty repeat, or remove it, then save again."

    @Environment(SessionModel.self) private var session
    @State private var model: BuilderModel<CardioDraft>
    /// A save was refused, so an empty repeat is shown as an error.
    @State private var isRefused = false
    @State private var movement: MovementTarget?
    @State private var adding: AddStepPlace?
    // Kept while the builder is open, so that the database is asked for once.
    @State private var catalog = RemoteViewModel<CatalogViewData>()

    init(model: BuilderModel<CardioDraft>) {
        _model = State(initialValue: model)
    }

    var body: some View {
        let shape = model.shape
        BuilderShell(
            model: model, type: PlanType(rawValue: model.draft.sport.rawValue) ?? .other,
            isEmpty: model.draft.steps.isEmpty, add: "Add a step", addIdentifier: AccessibilityID.builderAddStep,
            startAdding: { adding = .end },
            blocked: {
                model.draft.hasEmptyRepeat ? PlanSaveModel.Failure(message: Self.emptyRepeatMessage) : nil
            },
            refused: { isRefused = true }
        ) {
            stats(shape)
        } content: {
            steps
        }
        .addStepPopup(draft: $model.draft, place: $adding)
        .fullScreenCover(item: $movement) { picker($0) }
    }

    @ViewBuilder private func stats(_ shape: WorkoutShape?) -> some View {
        let minutes = shape?.seconds.map { "\(max(1, Int(($0 / 60).rounded())))" }
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 44) {
                MinutesStat(minutes: $model.draft.details.durationMinutes, calculated: minutes)
                if let shape { ShapeStat(shape: shape, sport: model.draft.sport, unit: model.units?.distance ?? .km) }
            }
            if let shape, !shape.bars.isEmpty {
                VStack(spacing: 6) {
                    WorkoutShapeView(shape: shape, color: WorkoutStyle.color(model.draft.sport.rawValue))
                    HStack {
                        Text("Start")
                        Spacer()
                        Text(end(shape, minutes))
                    }
                    .font(.dm(13))
                    .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func end(_ shape: WorkoutShape, _ calculated: String?) -> String {
        let typed = model.draft.details.durationMinutes
        guard let minutes = typed.isEmpty ? calculated : typed else { return "" }
        return "\(shape.isAbout ? "about " : "")\(minutes) min"
    }

    @ViewBuilder private var steps: some View {
        if model.draft.steps.isEmpty {
            EmptyPart(title: "No steps yet") {
                Text("Add them one by one, or").font(.dm(15)).foregroundStyle(Theme.muted)
                Button("Start with warm up, active and cool down") {
                    for type in [StepType.warmup, .active, .cooldown] { model.draft.add(type) }
                }
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.builderStep("add", "usual"))
            }
        } else if let units = model.units {
            StepList(
                draft: $model.draft,
                context: StepContext(
                    units: units, sport: model.draft.sport,
                    movementName: { model.exercise($0)?.name ?? "Unknown exercise" }, lastText: model.lastText,
                    chooseMovement: { movement = MovementTarget(id: $0, name: $1) },
                    addToRepeat: { adding = .inRepeat($0) }, showsEmptyRepeatError: isRefused))
        }
    }

    private func picker(_ target: MovementTarget) -> some View {
        ExercisePickerSheet(
            library: model.library, catalog: catalog, last: model.last,
            loadCatalog: { await session.loadCatalog(into: catalog) },
            add: { picked in
                model.addToLibrary(picked)
                if let row = picked.first, var step = model.draft.step(target.id) {
                    step.exerciseId = row.id
                    model.draft.update(step)
                }
            },
            isSingle: true, title: "Choose exercise")
    }
}

/// The distance, or how many efforts and how long: "3 × 10 min".
struct ShapeStat: View {
    let shape: WorkoutShape
    let sport: Sport
    let unit: DistanceUnit

    var body: some View {
        if let distance = shape.distanceM {
            let text = UnitFormat.formatSportDistance(distance, sport: sport.rawValue, unit)
            let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
            Stat(value: parts.first ?? text, unit: parts.count > 1 ? parts[1] : nil, label: "distance")
        } else {
            Stat(
                value: shape.efforts == 0 ? "–" : "\(shape.efforts)",
                unit: shape.effortLength.map { "× \($0)" }, label: shape.efforts == 1 ? "effort" : "efforts")
        }
    }
}
