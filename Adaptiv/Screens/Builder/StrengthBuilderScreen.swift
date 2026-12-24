import AdaptivKit
import SwiftUI

/// The web app's strength builder: a new workout on one or several days, or a planned one edited.
struct StrengthBuilderScreen: View {
    private struct RestTarget: Identifiable {
        let id: UUID
    }

    @Environment(SessionModel.self) private var session
    @State private var model: BuilderModel<StrengthDraft>
    // Kept while the builder is open, so that the database is asked for once.
    @State private var catalog = RemoteViewModel<CatalogViewData>()
    @State private var isPicking = false
    @State private var restTarget: RestTarget?

    init(target: BuilderTarget) {
        self.init(model: .strength(target))
    }

    /// For an edit whose workout is already read.
    init(model: BuilderModel<StrengthDraft>) {
        _model = State(initialValue: model)
    }

    var body: some View {
        BuilderShell(model: model, title: title) {
            exercises
        }
        .sheet(isPresented: $isPicking) {
            ExercisePickerSheet(
                library: model.library, catalog: catalog,
                loadCatalog: { await session.loadCatalog(into: catalog) },
                add: {
                    model.addToLibrary($0)
                    model.draft.add($0)
                })
        }
        .sheet(item: $restTarget) { target in
            restSheet(target.id)
        }
    }

    private var title: String {
        switch model.target {
        case .edit, .editTemplate: "Edit workout"
        case .create, .createTemplate: "New strength workout"
        case .adhoc: "Start strength workout"
        }
    }

    private var unit: WeightUnit { model.units?.weight ?? .kg }

    private var exercises: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Exercises")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            if model.draft.exercises.isEmpty {
                Text("No exercises yet. Add some below.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(Array(model.draft.exercises.enumerated()), id: \.element.key) { index, exercise in
                let key = exercise.key
                let library = model.exercise(exercise.exerciseId)
                ExerciseCard(
                    exercise: binding(to: exercise), number: index + 1, count: model.draft.exercises.count,
                    name: library?.name ?? "Unknown exercise", libraryRestS: library?.defaultRestS,
                    unit: unit,
                    editRest: {
                        Keyboard.hide()
                        restTarget = RestTarget(id: key)
                    },
                    move: { model.draft.moveExercise(key, by: $0) },
                    remove: { model.draft.removeExercise(key) })
            }
            Button {
                Keyboard.hide()
                isPicking = true
            } label: {
                Label("Add Exercise", systemImage: "plus")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.builderAddExercise)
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

    @ViewBuilder private func restSheet(_ key: UUID) -> some View {
        if let exercise = model.draft.exercises.first(where: { $0.key == key }) {
            let library = model.exercise(exercise.exerciseId)
            RestSheet(
                title: "\(library?.name ?? "Unknown exercise"): rest",
                seconds: exercise.effectiveRestS(libraryDefault: library?.defaultRestS)
            ) { seconds in
                if let index = model.draft.exercises.firstIndex(where: { $0.key == key }) {
                    model.draft.exercises[index].restS = String(seconds)
                }
            }
        }
    }
}
