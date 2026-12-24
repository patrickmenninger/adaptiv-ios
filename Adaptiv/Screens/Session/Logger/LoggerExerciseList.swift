import AdaptivKit
import SwiftUI

/// The exercises: one exercise or superset open on the blue panel, the others a line each.
struct LoggerExerciseList: View {
    let model: StrengthLoggerModel
    let edits: LoggerEdits
    let log: SessionLog
    let state: LoggerState

    var body: some View {
        ForEach(state.units) { unit in
            group(unit).id(unit.key)
        }
    }

    /// Where the block is among all, from 1.
    private func place(_ block: LogBlock) -> Int {
        (log.blocks.firstIndex { $0.id == block.id } ?? 0) + 1
    }

    @ViewBuilder private func group(_ unit: LoggerFocus.Unit) -> some View {
        let open = state.isOpen(unit, concerning: edits.form?.blockId)
        if unit.supersetId == nil {
            members(unit, open: open)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(state.supersetTitle(unit, isOpen: open))
                        .font(.dm(15, .semibold))
                        .foregroundStyle(Theme.structureText)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if open, let rest = log.restAfterRound(unit) {
                        Text(rest)
                            .font(.dm(14))
                            .foregroundStyle(Theme.muted)
                            .accessibilityIdentifier(AccessibilityID.loggerRestAfterRound)
                    }
                }
                .padding(.top, 12)
                members(unit, open: open)
            }
        }
    }

    private func members(_ unit: LoggerFocus.Unit, open: Bool) -> some View {
        ForEach(unit.blocks) { block in
            if open {
                LoggerExerciseCard(
                    model: model, edits: edits, log: log, state: state, block: block, number: place(block)
                )
                .padding(.vertical, 6)
            } else {
                closed(block, in: unit)
            }
        }
    }

    private func closed(_ block: LogBlock, in unit: LoggerFocus.Unit) -> some View {
        let name = state.name(of: block)
        let progress = LoggerFocus.progress(block, removed: state.removed)
        let removal = log.removal(of: block)
        let isDone = removal == nil && progress.total > 0 && progress.done == progress.total
        let detail = removal.map { log.replacementName($0) == nil ? "Removed" : "Replaced" }
            ?? summary(block, done: progress.done, of: progress.total)
        return Button {
            model.choice = LoggerFocus.OpenChoice(forActive: state.activeKey, key: unit.key)
        } label: {
            HStack(spacing: 8) {
                Text(name)
                    .font(.dm(17, isDone || removal != nil ? .regular : .semibold))
                    .foregroundStyle(isDone || removal != nil ? Theme.muted : Theme.foreground)
                    .strikethrough(removal != nil)
                Spacer(minLength: 8)
                Text(detail).font(.dm(14)).foregroundStyle(Theme.muted).lineLimit(1)
                if isDone { Icon.check.view(18).foregroundStyle(Theme.muted) }
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(detail)\(isDone ? ", done" : ""). Open")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.loggerClosed(place(block)))
    }

    private func summary(_ block: LogBlock, done: Int, of total: Int) -> String {
        if done > 0 { return done == total ? "\(done) \(done == 1 ? "set" : "sets")" : "\(done) of \(total) sets" }
        let plan = model.planBlocks.first { $0.plannedExerciseId == block.plannedExerciseId }
        return LoggerFocus.planLine(plan, removedSets: state.removed.sets, unit: log.unit)
            ?? "\(total) \(total == 1 ? "set" : "sets")"
    }
}
