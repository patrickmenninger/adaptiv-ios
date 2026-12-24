import AdaptivKit
import SwiftUI

/// A lifting workout: a new general one, one planned on a day, an edit, or one started at once.
struct StrengthBuilderScreen: View {
    @Environment(SessionModel.self) private var session
    @State private var model: BuilderModel<StrengthDraft>
    // Kept while the builder is open, so that the database is asked for once.
    @State private var catalog = RemoteViewModel<CatalogViewData>()
    @State private var isPicking = false

    init(target: BuilderTarget) {
        self.init(model: .strength(target))
    }

    /// For an edit whose workout is already read.
    init(model: BuilderModel<StrengthDraft>) {
        _model = State(initialValue: model)
    }

    var body: some View {
        BuilderShell(
            model: model, type: .strength, isEmpty: model.draft.exercises.isEmpty,
            add: model.draft.exercises.isEmpty ? "Add exercises" : "Add exercise",
            addIdentifier: AccessibilityID.builderAddExercise, startAdding: { isPicking = true }
        ) {
            stats
        } content: {
            exercises
        }
        .fullScreenCover(isPresented: $isPicking) {
            ExercisePickerSheet(
                library: model.library, catalog: catalog, last: model.last,
                loadCatalog: { await session.loadCatalog(into: catalog) },
                add: {
                    model.addToLibrary($0)
                    model.draft.add($0)
                })
        }
    }

    private var stats: some View {
        let count = model.draft.exercises.count
        let sets = model.draft.exercises.reduce(0) { $0 + $1.sets.count }
        return HStack(alignment: .top) {
            Stat(value: "\(count)", label: count == 1 ? "exercise" : "exercises")
            Spacer()
            Stat(value: "\(sets)", label: sets == 1 ? "set" : "sets")
            Spacer()
            MinutesStat(minutes: $model.draft.details.durationMinutes)
        }
        .padding(.trailing, 10)
    }

    @ViewBuilder private var exercises: some View {
        if model.draft.exercises.isEmpty {
            EmptyPart(title: "No exercises yet") {
                Text("Add them, then set the reps and weight").font(.dm(15)).foregroundStyle(Theme.muted)
            }
        }
        ForEach(Array(model.draft.exercises.enumerated()), id: \.element.key) { index, exercise in
            let key = exercise.key
            let library = model.exercise(exercise.exerciseId)
            ExerciseSection(
                exercise: binding(to: exercise), number: index + 1, count: model.draft.exercises.count,
                name: library?.name ?? "Unknown exercise", last: model.lastText(exercise.exerciseId),
                isBodyWeight: library?.equipment?.lowercased().contains("body") == true,
                libraryRestS: library?.defaultRestS, unit: model.units?.weight ?? .kg,
                move: { model.draft.moveExercise(key, by: $0) },
                remove: { model.draft.removeExercise(key) })
        }
    }

    /// Bound by key, not by place: a field may still be asked after its exercise was removed.
    private func binding(to exercise: DraftExercise) -> Binding<DraftExercise> {
        Binding(
            get: { model.draft.exercises.first { $0.key == exercise.key } ?? exercise },
            set: { value in
                if let index = model.draft.exercises.firstIndex(where: { $0.key == exercise.key }) {
                    model.draft.exercises[index] = value
                }
            })
    }
}

/// The middle of a builder with nothing in it yet.
struct EmptyPart<Hint: View>: View {
    let title: String
    @ViewBuilder let hint: Hint

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.dm(18, .semibold)).foregroundStyle(Theme.foreground)
            hint
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 90)
        .overlay(alignment: .top) { Hairline() }
    }
}
