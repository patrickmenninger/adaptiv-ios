import AdaptivKit
import SwiftUI

/// The open exercise: its note, its sets and "Add Set", or the line of a removed one. The web app's
/// `block-card.tsx`.
struct LoggerExerciseCard: View {
    let model: StrengthLoggerModel
    let edits: LoggerEdits
    let log: SessionLog
    let state: LoggerState
    let block: LogBlock
    /// Its place from 1.
    let number: Int

    @Environment(\.dynamicTypeSize) var typeSize
    @State var removing: UUID?
    /// The sets of a removed exercise are hidden until asked for.
    @State var showsRemoved = false

    private var name: String { state.name(of: block) }

    private var plan: LivePlanBlock? {
        model.planBlocks.first { $0.plannedExerciseId == block.plannedExerciseId }
    }

    private var removal: LogDeviation? { log.removal(of: block) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let removal {
                removedHeader(removal)
                if showsRemoved { sets }
            } else {
                header
                if let replaced = log.replacedName(by: block.id) {
                    Text("Replaces \(replaced)")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                        .accessibilityIdentifier(AccessibilityID.loggerReplaces(number))
                }
                form
                sets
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
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.loggerName(number))
                if let scheme = LoggerFocus.schemeText(plan, removedSets: state.removed.sets) {
                    Text(scheme)
                        .font(.app(.caption, .semibold))
                        .foregroundStyle(Theme.muted)
                }
                // At accessibility sizes there is no room beside the name.
                if typeSize.isAccessibilitySize { restPill }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize { restPill }
            menu
        }
    }

    /// The rest the next sets of this exercise start; a tap changes it.
    private var restPill: some View {
        let text = Rest.text(log.restSeconds(block))
        return Button {
            Keyboard.hide()
            edits.sheet = .rest(block.id)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "clock")
                Text(text).monospacedDigit()
            }
            .font(.app(.caption, .bold))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 8)
            .frame(minHeight: 30)
            .background(Theme.cell, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name): Rest: \(text), change rest")
        .accessibilityIdentifier(AccessibilityID.loggerRest(number))
    }

    private func removedHeader(_ recorded: LogDeviation) -> some View {
        let status = LoggerText.removedStatus(
            replacement: log.replacementName(recorded), reason: recorded.reason,
            loggedSets: block.rows.filter(\.isLogged).count)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                showsRemoved.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: showsRemoved ? "chevron.down" : "chevron.right")
                        .foregroundStyle(Theme.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.app(.subheadline, .semibold))
                            .strikethrough()
                            .foregroundStyle(Theme.muted)
                        Text(status)
                            .font(.app(.footnote))
                            .foregroundStyle(Theme.foreground)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name): \(status)")
            .accessibilityHint(showsRemoved ? "Hides the sets" : "Shows the sets")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(AccessibilityID.loggerRemoved(number))
            HStack {
                LoggerQuietButton(text: "Undo") {
                    if let change = log.changes.first(where: { $0.id == recorded.id }) { edits.delete(change) }
                }
                .accessibilityLabel("Undo: \(name)")
                .accessibilityIdentifier(AccessibilityID.loggerUndo(number))
                Spacer()
                // Only "Remove from superset" is left for a removed exercise.
                if block.supersetId != nil { menu }
            }
        }
    }

    /// The planned sets that are not removed; an extra set has its own button.
    private var removableSets: [(row: LogRow, place: Int)] {
        block.rows.enumerated()
            .filter { $0.element.plannedSetId != nil && log.removal(ofSet: $0.element.plannedSetId) == nil }
            .map { (row: $0.element, place: $0.offset + 1) }
    }

    private var menu: some View {
        Menu {
            if block.supersetId != nil {
                Button("Remove from superset") {
                    edits.problem = model.removeFromSuperset(block.id)
                }
            }
            if removal == nil {
                Button("Replace exercise") {
                    Keyboard.hide()
                    edits.sheet = .replace(block.id)
                }
                // Here and not on each row, which would make every set a line taller.
                if !removableSets.isEmpty {
                    Menu("Remove set") {
                        ForEach(removableSets, id: \.row.key) { set in
                            Button("Set \(set.place)") {
                                edits.open(.removeSet(block: block.id, row: set.row.key))
                            }
                        }
                    }
                }
                Button("Remove exercise", role: .destructive) { edits.askRemove(block) }
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(Theme.foreground)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("\(name): options")
        }
        .accessibilityIdentifier(AccessibilityID.loggerMenu(number))
    }

    @ViewBuilder private var form: some View {
        switch edits.form {
        case .replace(block.id, let exercise)?:
            Text("Replace with \(exercise.name)")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            LoggerReasonForm(edits: edits, question: "Why replace this exercise?", confirmLabel: "Confirm replace")
        case .removeExercise(block.id)?:
            LoggerReasonForm(edits: edits, question: "Why remove this exercise?", confirmLabel: "Confirm remove")
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var sets: some View {
        TextField("Notes for this exercise", text: note, axis: .vertical)
            .font(.app(.footnote))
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
        .font(.app(.caption2, .bold))
        .foregroundStyle(Theme.muted)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func rowView(_ row: LogRow, place: Int) -> some View {
        let setRemoval = log.removal(ofSet: row.plannedSetId)
        if !row.isLogged, row.plannedSetId != nil, let change = setRemoval ?? removal {
            removedSet(change, place: place, canUndo: setRemoval != nil)
        } else if edits.form == .removeSet(block: block.id, row: row.key) {
            Text("Set \(place) — removing")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            LoggerReasonForm(edits: edits, question: "Why remove this set?", confirmLabel: "Confirm remove")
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

    private func removedSet(_ change: LogDeviation, place: Int, canUndo: Bool) -> some View {
        HStack(spacing: 8) {
            Text("Set \(place) removed\(change.reason.map { " — \($0)" } ?? "")")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(AccessibilityID.loggerSet(number, place, "removed"))
            if canUndo {
                LoggerQuietButton(text: "Undo") {
                    edits.problem = model.removeChange(change.id)
                }
                .accessibilityLabel("Undo: \(name) set \(place)")
                .accessibilityIdentifier(AccessibilityID.loggerSet(number, place, "undo"))
            }
        }
        .frame(minHeight: 44)
    }

    private var addButton: some View {
        Button {
            model.edit { $0.addExtraRow(block.id) }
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
        .accessibilityIdentifier(AccessibilityID.loggerAddSet(number))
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
