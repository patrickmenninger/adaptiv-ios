import AdaptivKit
import SwiftUI

/// The open exercise on its blue panel: what to aim for, its sets and its note, or the line of a removed one.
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
    @State var isNoted = false

    private var name: String { state.name(of: block) }

    private var plan: LivePlanBlock? {
        model.planBlocks.first { $0.plannedExerciseId == block.plannedExerciseId }
    }

    private var removal: LogDeviation? { log.removal(of: block) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let removal {
                removedHeader(removal)
                if showsRemoved { sets }
            } else {
                header
                if let replaced = log.replacedName(by: block.id) {
                    Text("In place of \(replaced)")
                        .font(.dm(14))
                        .foregroundStyle(LoggerSetRow.quiet)
                        .accessibilityIdentifier(AccessibilityID.loggerReplaces(number))
                }
                form
                sets
                footer
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background { BluePanel() }
        .padding(.horizontal, -12)
        .alert("Remove this logged set?", isPresented: isRemoving) {
            Button("Remove", role: .destructive) {
                if let key = removing { remove(key) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ExerciseName(
                    name: name, equipment: state.equipment(of: block), size: 22, quiet: LoggerSetRow.quiet
                )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.loggerName(number))
                let progress = LoggerFocus.progress(block, removed: state.removed)
                if progress.total > 0 {
                    Text(progress.done < progress.total ? "Set \(progress.done + 1) of \(progress.total)" : "All sets done")
                        .font(.dm(15))
                        .foregroundStyle(LoggerSetRow.quiet)
                }
                menu
            }
            // What every set aims for, and the rest, which a tap changes.
            HStack(spacing: 4) {
                if let rpe = LoggerFocus.sharedRpe(plan, removedSets: state.removed.sets) {
                    Text("Aim for RPE \(LoggerText.number(rpe)).").font(.dm(15)).foregroundStyle(LoggerSetRow.quiet)
                }
                restButton
            }
        }
    }

    private var restButton: some View {
        let text = Rest.text(log.restSeconds(block))
        return Button {
            Keyboard.hide()
            edits.sheet = .rest(block.id)
        } label: {
            Text("Rest \(text.lowercased())").font(.dm(15, .semibold)).frame(minHeight: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), rest \(text), change")
        .accessibilityIdentifier(AccessibilityID.loggerRest(number))
    }

    private func removedHeader(_ recorded: LogDeviation) -> some View {
        let status = LoggerText.removedStatus(
            replacement: log.replacementName(recorded), reason: recorded.reason,
            loggedSets: block.rows.filter(\.isLogged).count)
        return HStack(spacing: 8) {
            Button {
                showsRemoved.toggle()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.dm(18, .semibold)).strikethrough()
                    Text(status).font(.dm(14)).foregroundStyle(LoggerSetRow.quiet)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name): \(status)")
            .accessibilityHint(showsRemoved ? "Hides the sets" : "Shows the sets")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(AccessibilityID.loggerRemoved(number))
            words("Undo") {
                if let change = log.changes.first(where: { $0.id == recorded.id }) { edits.delete(change) }
            }
            .accessibilityLabel("Undo: \(name)")
            .accessibilityIdentifier(AccessibilityID.loggerUndo(number))
            // Only "Remove from superset" is left for a removed exercise.
            if block.supersetId != nil { menu }
        }
    }

    /// The planned sets that are not removed, and the extra ones.
    private var removableSets: [(row: LogRow, place: Int)] {
        block.rows.enumerated()
            .filter { log.removal(ofSet: $0.element.plannedSetId) == nil }
            .map { (row: $0.element, place: $0.offset + 1) }
    }

    private var menu: some View {
        Menu {
            if block.supersetId != nil {
                Button("Remove from superset") { edits.problem = model.removeFromSuperset(block.id) }
            }
            if removal == nil {
                Button("Replace exercise") {
                    Keyboard.hide()
                    edits.sheet = .replace(block.id)
                }
                if !removableSets.isEmpty {
                    Menu("Remove set") {
                        ForEach(removableSets, id: \.row.key) { set in
                            Button("Set \(set.place)") { removeSet(set.row) }
                        }
                    }
                }
                Button("Remove exercise", role: .destructive) { edits.askRemove(block) }
            }
        } label: {
            Icon.more.view(22).frame(width: 44, height: 40).contentShape(Rectangle())
        }
        .padding(.trailing, -10)
        .accessibilityLabel("\(name), options")
        .accessibilityIdentifier(AccessibilityID.loggerMenu(number))
    }

    @ViewBuilder private var form: some View {
        switch edits.form {
        case .replace(block.id, let exercise)?:
            Text("Replace with \(exercise.name)").font(.dm(15)).foregroundStyle(LoggerSetRow.quiet)
            LoggerReasonForm(edits: edits, question: "Why replace this exercise?", confirmLabel: "Replace")
        case .removeExercise(block.id)?:
            LoggerReasonForm(edits: edits, question: "Why remove this exercise?", confirmLabel: "Remove")
        default:
            EmptyView()
        }
    }

    // MARK: - Sets

    @ViewBuilder private var sets: some View {
        if !typeSize.isAccessibilitySize { columnNames }
        ForEach(Array(block.rows.enumerated()), id: \.element.key) { index, row in
            rowView(row, place: index + 1)
        }
    }

    private var columnNames: some View {
        HStack(spacing: LoggerSetRow.spacing) {
            Text("Set").fixedSize().frame(width: LoggerSetRow.numberWidth, alignment: .leading)
            Text("Previous").frame(width: LoggerSetRow.previousWidth, alignment: .leading)
            Text(log.unit.rawValue).frame(maxWidth: .infinity)
            Text("Reps").frame(maxWidth: .infinity)
            Text("RPE").frame(maxWidth: .infinity)
            Color.clear.frame(width: LoggerSetRow.checkWidth, height: 1)
        }
        .font(.dm(13, .medium))
        .foregroundStyle(LoggerSetRow.quiet)
        .padding(.top, 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func rowView(_ row: LogRow, place: Int) -> some View {
        let setRemoval = log.removal(ofSet: row.plannedSetId)
        if !row.isLogged, row.plannedSetId != nil, let change = setRemoval ?? removal {
            removedSet(change, place: place, canUndo: setRemoval != nil)
        } else if edits.form == .removeSet(block: block.id, row: row.key) {
            LoggerReasonForm(edits: edits, question: "Why remove set \(place)?", confirmLabel: "Remove")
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
            Text("\(place)").font(.dm(16)).frame(width: LoggerSetRow.numberWidth, alignment: .leading)
            Text("Removed\(change.reason.map { ", \($0)" } ?? "")")
                .font(.dm(15))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier(AccessibilityID.loggerSet(number, place, "removed"))
            if canUndo {
                words("Undo") { edits.problem = model.removeChange(change.id) }
                    .accessibilityLabel("Undo: \(name), set \(place)")
                    .accessibilityIdentifier(AccessibilityID.loggerSet(number, place, "undo"))
            }
        }
        .foregroundStyle(LoggerSetRow.quiet)
        .frame(minHeight: 44)
    }

    @ViewBuilder private var footer: some View {
        if isNoted || !block.notes.isEmpty {
            TextField(text: note, axis: .vertical) { Text("Note for this exercise").foregroundStyle(.white.opacity(0.55)) }
                .font(.dm(15))
                .lineLimit(1...6)
                .tint(.white)
                .frame(minHeight: 40)
                .accessibilityLabel("\(name), note")
                .accessibilityIdentifier(AccessibilityID.loggerNotes(number))
        }
        HStack {
            words("Add a set") { model.edit { $0.addExtraRow(block.id) } }
                .accessibilityLabel("Add a set to \(name)")
                .accessibilityIdentifier(AccessibilityID.loggerAddSet(number))
            Spacer()
            if !isNoted, block.notes.isEmpty {
                words("Add a note") { isNoted = true }.opacity(0.85)
            }
        }
    }

    private func words(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.dm(15, .semibold)).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    /// A planned set needs a reason; an extra one does not.
    private func removeSet(_ row: LogRow) {
        if row.plannedSetId == nil { ask(row) } else { edits.open(.removeSet(block: block.id, row: row.key)) }
    }

    /// A logged set is asked about first; an open one has nothing to lose.
    private func ask(_ row: LogRow) {
        if row.isLogged { removing = row.key } else { remove(row.key) }
    }

    private func remove(_ key: UUID) {
        model.edit { $0.removeRow(block.id, key) }
    }
}
