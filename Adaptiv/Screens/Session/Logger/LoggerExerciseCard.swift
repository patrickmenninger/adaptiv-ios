import AdaptivKit
import SwiftUI

/// The open exercise: its note, its sets and "Add Set". The web app's `block-card.tsx`.
struct LoggerExerciseCard: View {
    let model: StrengthLoggerModel
    let log: SessionLog
    let state: LoggerState
    let block: LogBlock
    /// Its place from 1.
    let number: Int

    @Environment(\.dynamicTypeSize) var typeSize
    @State var removing: UUID?

    private var name: String { state.name(of: block) }

    private var plan: LivePlanBlock? {
        model.planBlocks.first { $0.plannedExerciseId == block.plannedExerciseId }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if state.removed.isRemoved(block) {
                Text("Exercise removed\(reason(exercise: block.plannedExerciseId))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            TextField("Notes for this exercise", text: note, axis: .vertical)
                .font(.footnote)
                .lineLimit(1...6)
                .builderInput()
                .accessibilityLabel("\(name): notes")
                .accessibilityIdentifier(AccessibilityID.loggerNotes(number))
            if !typeSize.isAccessibilitySize {
                columnNames
            }
            ForEach(Array(block.rows.enumerated()), id: \.element.key) { index, row in
                rowView(row, place: index + 1)
            }
            if !state.removed.isRemoved(block) {
                addButton
            }
        }
        .padding(12)
        .card()
        .alert("Remove this logged set?", isPresented: isRemoving) {
            Button("Remove", role: .destructive) {
                if let key = removing { remove(key) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            InitialsBadge(name: name)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.headline)
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.loggerName(number))
                if let scheme = LoggerFocus.schemeText(plan, removedSets: state.removed.sets) {
                    Text(scheme)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var columnNames: some View {
        HStack(spacing: LoggerSetRow.spacing) {
            Text("Set").frame(width: LoggerSetRow.numberWidth)
            Text("Prev").frame(width: LoggerSetRow.previousWidth)
            Text(log.unit.rawValue).frame(maxWidth: .infinity)
            Text("Reps").frame(maxWidth: .infinity)
            Text("RPE").frame(maxWidth: .infinity)
            Color.clear.frame(width: 44, height: 1)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(Theme.muted)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func rowView(_ row: LogRow, place: Int) -> some View {
        if !row.isLogged, state.removed.isRemoved(row) || state.removed.isRemoved(block) {
            if state.removed.isRemoved(row) {
                Text("Set \(place) removed\(reason(set: row.plannedSetId))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        } else {
            let previous = model.performance[block.exerciseId]?.sessions.first?.sets
            let target = plan?.sets.first { $0.plannedSetId == row.plannedSetId }
            LoggerSetRow(
                row: row, place: place, exercise: number, name: name, unit: log.unit,
                previous: previous.flatMap { $0.indices.contains(place - 1) ? $0[place - 1] : nil },
                target: target, isNext: state.highlight?.rowKey == row.key, error: model.rowErrors[row.key],
                reps: text(row, \.reps), weight: text(row, \.weight), rpe: text(row, \.rpe),
                toggle: { toggle(row) },
                remove: row.plannedSetId == nil ? { ask(row) } : nil)
        }
    }

    private var addButton: some View {
        Button {
            model.edit { $0.addExtraRow(block.id) }
        } label: {
            Label("Add Set", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add set to \(name)")
        .accessibilityIdentifier(AccessibilityID.loggerAddSet(number))
    }

    /// " — reason", or nothing.
    private func reason(set: UUID? = nil, exercise: UUID? = nil) -> String {
        let change = log.deviations.first {
            set != nil
                ? $0.kind == .removedSet && $0.plannedSetId == set
                : $0.kind == .removedExercise && $0.plannedExerciseId == exercise
        }
        return change?.reason.map { " — \($0)" } ?? ""
    }

    private var note: Binding<String> {
        Binding(
            get: { block.notes },
            set: { value in model.edit { $0.setBlockNote(block.id, value) } }
        ).limited(to: FinishCheck.exerciseNote)
    }

    private func text(_ row: LogRow, _ field: WritableKeyPath<LogRow, String> & Sendable) -> Binding<String> {
        Binding(
            get: { model.log?.row(block.id, row.key)?[keyPath: field] ?? "" },
            set: { value in model.patch(block.id, row.key) { $0[keyPath: field] = value } })
    }

    private func toggle(_ row: LogRow) {
        if let refused = model.toggle(block.id, row.key) {
            AccessibilityNotification.Announcement(refused).post()
        }
    }

    private var isRemoving: Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    /// A logged set is asked about first; an open one has nothing to lose.
    private func ask(_ row: LogRow) {
        if row.isLogged {
            removing = row.key
        } else {
            remove(row.key)
        }
    }

    private func remove(_ key: UUID) {
        model.edit { $0.removeRow(block.id, key) }
    }
}
