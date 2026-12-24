import AdaptivKit
import SwiftUI

/// The exercises as done. A tap opens planned against actual, set by set.
struct FinishedExerciseList: View {
    let strength: FinishedStrength
    @Binding var openUnit: String?
    // Not private, or the memberwise initializer would be.
    @Environment(AppNavigator.self) var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = strength.emptyText {
                Text(empty).font(.dm(15)).foregroundStyle(Theme.muted).padding(.vertical, 12)
            }
            ForEach(strength.units) { unit in
                if let letter = unit.letter {
                    Text("Superset \(letter)")
                        .font(.dm(14, .semibold))
                        .foregroundStyle(Theme.structureText)
                        .padding(.top, 13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { Hairline() }
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(unit.exercises) { exercise in
                    row(exercise)
                        .overlay(alignment: .top) {
                            if unit.letter == nil || exercise.id != unit.exercises.first?.id { Hairline() }
                        }
                }
            }
        }
    }

    private func row(_ exercise: FinishedStrength.Exercise) -> some View {
        let isOpen = openUnit == exercise.id
        return VStack(alignment: .leading, spacing: 7) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { openUnit = isOpen ? nil : exercise.id }
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Text(exercise.name)
                            .font(.dm(18, .bold))
                            .foregroundStyle(exercise.isRemoved ? Theme.muted : Theme.foreground)
                            .strikethrough(exercise.isRemoved)
                        Spacer(minLength: 8)
                        if exercise.hasRecord {
                            Text("New best set").font(.dm(14, .semibold)).foregroundStyle(Theme.structureText)
                        }
                        (isOpen ? Icon.chevronUp : .chevronDown).view(18).foregroundStyle(Theme.muted)
                    }
                    if !isOpen {
                        let cells = exercise.rows.compactMap(\.cell)
                        if cells.isEmpty || exercise.isRemoved {
                            Text(exercise.summary).font(.dm(14)).foregroundStyle(Theme.muted)
                        } else {
                            SetGrid(cells: cells)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(isOpen ? "Closes the sets" : "Shows planned and actual")
            .accessibilityIdentifier(AccessibilityID.finishedExercise(exercise.exerciseId.uuidString.lowercased()))
            if isOpen { sets(exercise) }
            ForEach([exercise.note, exercise.exerciseNote].compactMap { $0 }, id: \.self) { note in
                Text(note).font(.dm(14)).foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func sets(_ exercise: FinishedStrength.Exercise) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                Text("Set")
                if exercise.showsPlanned { Text("Planned") }
                if exercise.showsActual { Text("Actual") }
            }
            .font(.dm(13, .medium))
            .foregroundStyle(Theme.muted)
            ForEach(Array(exercise.rows.enumerated()), id: \.offset) { index, row in
                Hairline()
                GridRow {
                    Text("\(index + 1)").font(.dm(15)).foregroundStyle(Theme.muted)
                    if exercise.showsPlanned { lines(row.plannedLines, isMain: false) }
                    if exercise.showsActual {
                        if row.state == .removed {
                            lines(["Removed"] + (row.reason.map { $0.isEmpty ? [] : ["“\($0)”"] } ?? []), isMain: false)
                        } else {
                            lines(row.actualLines, isMain: true)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        if exercise.canOpen {
            Button("Open \(exercise.name)") { navigator.open(.exercise(exercise.exerciseId)) }
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 40)
                .buttonStyle(.plain)
                .accessibilityIdentifier(
                    AccessibilityID.finishedExerciseName(exercise.exerciseId.uuidString.lowercased()))
        }
    }

    private func lines(_ lines: [String], isMain: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(lines.first ?? "–")
                .font(.dm(16, isMain ? .bold : .regular))
                .foregroundStyle(isMain ? Theme.foreground : Theme.muted)
            ForEach(lines.dropFirst(), id: \.self) { Text($0).font(.dm(14)).foregroundStyle(Theme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
