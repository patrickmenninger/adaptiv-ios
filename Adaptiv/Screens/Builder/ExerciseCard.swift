import AdaptivKit
import SwiftUI

/// One exercise of the builder: rest, notes, its sets and the ways to move or remove it.
struct ExerciseCard: View {
    @Binding var exercise: DraftExercise
    /// Its place from 1.
    let number: Int
    let count: Int
    let name: String
    let libraryRestS: Int?
    let unit: WeightUnit
    let editRest: () -> Void
    let move: (Int) -> Void
    let remove: () -> Void

    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            TextField("Notes for this exercise", text: $exercise.instructions.limited(to: 1000), axis: .vertical)
                .font(.app(.footnote))
                .lineLimit(1...6)
                .builderInput()
                .accessibilityLabel("\(name): notes")
                .accessibilityIdentifier(AccessibilityID.builderNotes(number))
            if !typeSize.isAccessibilitySize && !exercise.sets.isEmpty {
                columnNames
            }
            // Bound by key, not by place: a row's fields may still be asked after it was removed.
            ForEach(Array(exercise.sets.enumerated()), id: \.element.key) { index, set in
                setRow(binding(to: set), index + 1)
            }
            Button {
                exercise.addSet()
            } label: {
                Label("Add Set", systemImage: "plus")
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add set to \(name)")
            .accessibilityIdentifier(AccessibilityID.builderAddSet(number))
        }
        .padding(14)
        .card()
    }

    private var header: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text("\(number). \(name)")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.builderExercise(number))
            HStack(spacing: 4) {
                restPill
                menu
            }
        }
    }

    private var restPill: some View {
        let text = RestTime.label(exercise.effectiveRestS(libraryDefault: libraryRestS))
        return Button(action: editRest) {
            Label(text, systemImage: "clock")
                .font(.app(.caption).monospacedDigit())
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 8)
                .frame(minHeight: 32)
                .background(Theme.cell, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name): \(text), change rest")
        .accessibilityIdentifier(AccessibilityID.builderRest(number))
    }

    private var menu: some View {
        Menu {
            Button("Move up", systemImage: "arrow.up") { move(-1) }
                .disabled(number == 1)
            Button("Move down", systemImage: "arrow.down") { move(1) }
                .disabled(number == count)
            Button("Remove exercise", systemImage: "trash", role: .destructive, action: remove)
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(Theme.foreground)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("\(name): options")
        }
        .accessibilityIdentifier(AccessibilityID.builderMenu(number))
    }

    private var columnNames: some View {
        HStack(spacing: 6) {
            Text("Set").frame(width: 24)
            Text("Weight, \(unit.rawValue)").frame(maxWidth: .infinity)
            Text("Reps").frame(maxWidth: .infinity)
            Text("Max").frame(maxWidth: .infinity)
            Text("RPE").frame(maxWidth: .infinity)
            Color.clear.frame(width: 44, height: 1)
        }
        .font(.app(.caption2, .bold))
        .foregroundStyle(Theme.muted)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func setRow(_ set: Binding<DraftSet>, _ place: Int) -> some View {
        let label = "\(name) set \(place)"
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Set \(place)")
                        .font(.app(.subheadline, .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    delete(set.wrappedValue.key, place)
                }
                labelled("Weight, \(unit.rawValue)") {
                    cell(set.targetWeight, "\(label) weight", place, "weight", .decimalPad)
                }
                labelled("Reps") { cell(set.targetReps, "\(label) reps", place, "reps", .numberPad) }
                labelled("Max reps") { cell(set.targetRepsMax, "\(label) max reps", place, "max", .numberPad) }
                labelled("RPE") { cell(set.targetRpe, "\(label) RPE", place, "rpe", .decimalPad) }
            }
        } else {
            HStack(spacing: 6) {
                Text("\(place)")
                    .font(.app(.subheadline, .semibold).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                cell(set.targetWeight, "\(label) weight", place, "weight", .decimalPad)
                cell(set.targetReps, "\(label) reps", place, "reps", .numberPad)
                cell(set.targetRepsMax, "\(label) max reps", place, "max", .numberPad)
                cell(set.targetRpe, "\(label) RPE", place, "rpe", .decimalPad)
                delete(set.wrappedValue.key, place)
            }
        }
    }

    private func binding(to set: DraftSet) -> Binding<DraftSet> {
        Binding(
            get: { exercise.sets.first { $0.key == set.key } ?? set },
            set: { value in
                if let index = exercise.sets.firstIndex(where: { $0.key == set.key }) {
                    exercise.sets[index] = value
                }
            })
    }

    private func labelled<Field: View>(_ text: String, @ViewBuilder _ content: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            content()
        }
    }

    private func cell(
        _ text: Binding<String>, _ label: String, _ place: Int, _ field: String, _ keyboard: UIKeyboardType
    ) -> some View {
        TextField("—", text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.app(.subheadline).monospacedDigit())
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityLabel(label)
            .accessibilityIdentifier(AccessibilityID.builderSet(number, place, field))
    }

    private func delete(_ key: UUID, _ place: Int) -> some View {
        Button {
            exercise.removeSet(key)
        } label: {
            Image(systemName: "minus.circle")
                .foregroundStyle(Theme.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Delete set \(place) of \(name)")
        .accessibilityIdentifier(AccessibilityID.builderSet(number, place, "delete"))
    }
}
