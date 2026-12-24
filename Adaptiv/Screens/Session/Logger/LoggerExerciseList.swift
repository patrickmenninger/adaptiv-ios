import AdaptivKit
import SwiftUI

/// The exercises: one exercise or superset open, the others a line each.
struct LoggerExerciseList: View {
    let model: StrengthLoggerModel
    let edits: LoggerEdits
    let log: SessionLog
    let state: LoggerState

    var body: some View {
        ForEach(state.units) { unit in
            group(unit)
                .id(unit.key)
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
                Text(state.supersetTitle(unit, isOpen: open))
                    .font(.app(.caption, .heavy))
                    .foregroundStyle(Theme.structureText)
                    .accessibilityAddTraits(.isHeader)
                if open, let rest = log.restAfterRound(unit) {
                    Text(rest)
                        .font(.app(.caption, .bold))
                        .foregroundStyle(Theme.muted)
                        .accessibilityIdentifier(AccessibilityID.loggerRestAfterRound)
                }
                members(unit, open: open)
            }
            .padding(.leading, 10)
            .overlay(alignment: .leading) {
                Theme.structureText.frame(width: 3)
            }
        }
    }

    private func members(_ unit: LoggerFocus.Unit, open: Bool) -> some View {
        ForEach(unit.blocks) { block in
            if open {
                LoggerExerciseCard(
                    model: model, edits: edits, log: log, state: state, block: block, number: place(block))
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
        let sub = removal.map { log.replacementName($0) == nil ? "Removed" : "Replaced" } ?? summary(block)
        let count = "\(progress.done)/\(progress.total)"
        return Button {
            model.choice = LoggerFocus.OpenChoice(forActive: state.activeKey, key: unit.key)
        } label: {
            HStack(spacing: 12) {
                InitialsBadge(name: name)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.app(.subheadline, .heavy))
                        .foregroundStyle(Theme.foreground)
                    Text(sub)
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.app(.title3))
                        .foregroundStyle(Theme.structureText)
                } else {
                    Text(count)
                        .font(.app(.caption, .bold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(12)
            .frame(minHeight: 56)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(sub), \(count) sets. Open")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.loggerClosed(place(block)))
    }

    private func summary(_ block: LogBlock) -> String {
        LoggerFocus.collapsedSubText(
            block: block, plan: model.planBlocks.first { $0.plannedExerciseId == block.plannedExerciseId },
            performance: model.performance[block.exerciseId], unit: log.unit, removed: state.removed)
    }
}

/// The exercise's initials in a tinted square.
struct InitialsBadge: View {
    let name: String

    var body: some View {
        Text(SessionText.exerciseInitials(name))
            .font(.app(.caption, .heavy))
            .foregroundStyle(Theme.cLift)
            .frame(width: 36, height: 36)
            .background(Theme.cLift.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            // A badge of fixed size; the name beside it grows with the text.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityHidden(true)
    }
}
