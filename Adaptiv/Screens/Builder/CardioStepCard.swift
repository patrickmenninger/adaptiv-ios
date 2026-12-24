import AdaptivKit
import SwiftUI

/// The small text buttons of a card: moving and removing.
private struct StepButton: View {
    let text: String
    let label: String
    let identifier: String
    var isOff = false
    let action: () -> Void

    var body: some View {
        Button {
            Keyboard.hide()
            action()
        } label: {
            Text(text)
                .font(.app(.footnote, .bold))
                .foregroundStyle(Theme.muted)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.4 : 1)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// Up, Down and Remove.
private struct StepMoves: View {
    @Binding var draft: CardioDraft
    let key: UUID
    let place: String
    let label: String
    let locked: Set<UUID>

    var body: some View {
        HStack(spacing: 4) {
            StepButton(
                text: "Up", label: "Move \(label) up", identifier: AccessibilityID.builderStep(place, "up"),
                isOff: !draft.canMove(key, by: -1, locked: locked)
            ) { draft.move(key, by: -1) }
            StepButton(
                text: "Down", label: "Move \(label) down",
                identifier: AccessibilityID.builderStep(place, "down"),
                isOff: !draft.canMove(key, by: 1, locked: locked)
            ) { draft.move(key, by: 1) }
            StepButton(
                text: "Remove", label: "Remove \(label)", identifier: AccessibilityID.builderStep(place, "remove"),
                isOff: !draft.canRemove(key, locked: locked)
            ) { draft.remove(key) }
        }
    }
}

/// One step that is not a repeat: its summary, and when open everything about it.
struct CardioStepCard: View {
    @Binding var draft: CardioDraft
    @Binding var cards: StepCards
    /// As it is now; changes go through the draft by key.
    let step: DraftStep
    /// "1", or "2.1" inside a repeat.
    let place: String
    /// "Step 1", or "Step 2, step 1".
    let label: String
    let isChild: Bool
    let units: Units
    /// The name of its movement, in an "other" workout.
    let movement: String?
    let chooseMovement: () -> Void
    /// Done steps of a running workout; this one is read only when it is among them.
    var locked: Set<UUID> = []

    var body: some View {
        if locked.contains(step.key) {
            done
        } else {
            card
        }
    }

    /// The summary only, with no way to open, move or remove it.
    private var done: some View {
        let summary = draft.summary(of: step, units: units, movement: movement)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.title)
                    .font(.app(.subheadline, .heavy))
                    .foregroundStyle(Theme.foreground)
                Text(summary.detail)
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DoneBadge()
        }
        .frame(minHeight: 44)
        .opacity(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(summary.title), \(summary.detail), Done")
        .accessibilityIdentifier(AccessibilityID.builderStep(place, "done"))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if cards.isOpen(step) {
                moves
                StepFields(
                    step: binding, place: place, label: label, isChild: isChild, sport: draft.sport,
                    units: units, movement: movement, chooseMovement: chooseMovement)
            }
        }
    }

    /// A field may still be asked after its step was removed.
    private var binding: Binding<DraftStep> {
        Binding(get: { draft.step(step.key) ?? step }, set: { draft.update($0) })
    }

    private var header: some View {
        let summary = draft.summary(of: step, units: units, movement: movement)
        let isOpen = cards.isOpen(step)
        return Button {
            Keyboard.hide()
            cards.toggle(step)
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(WorkoutStyle.color(draft.sport.rawValue))
                    .opacity(step.stepType.value == .active ? 1 : 0.4)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.title)
                        .font(.app(.subheadline, .heavy))
                        .foregroundStyle(Theme.foreground)
                    Text(summary.detail)
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.app(.footnote, .bold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(summary.title), \(summary.detail)")
        .accessibilityValue(isOpen ? "Open" : "Closed")
        .accessibilityIdentifier(AccessibilityID.builderStep(place, "header"))
    }

    @ViewBuilder private var moves: some View {
        let repeats = draft.repeatsNextTo(step.key, locked: locked)
        VStack(alignment: .leading, spacing: 0) {
            StepMoves(draft: $draft, key: step.key, place: place, label: label, locked: locked)
            if isChild && draft.canMoveOut(step.key, locked: locked) {
                StepButton(
                    text: "Move out", label: "Move \(label) out of the repeat",
                    identifier: AccessibilityID.builderStep(place, "moveOut")
                ) { draft.moveOutOfRepeat(step.key) }
            }
            if repeats.above {
                StepButton(
                    text: "Into repeat ↑", label: "Move \(label) into the repeat above",
                    identifier: AccessibilityID.builderStep(place, "intoAbove")
                ) { draft.moveIntoRepeat(step.key, .above) }
            }
            if repeats.below {
                StepButton(
                    text: "Into repeat ↓", label: "Move \(label) into the repeat below",
                    identifier: AccessibilityID.builderStep(place, "intoBelow")
                ) { draft.moveIntoRepeat(step.key, .below) }
            }
        }
    }
}

/// A repeat: how often, its notes and its steps.
struct CardioRepeatCard<Child: View>: View {
    @Binding var draft: CardioDraft
    @Binding var cards: StepCards
    let step: DraftStep
    /// Its place from 1.
    let place: Int
    let showsEmptyError: Bool
    /// Done steps of a running workout; a repeat among them keeps its count, notes and steps.
    var locked: Set<UUID> = []
    let child: (DraftStep, Int) -> Child

    private var isDone: Bool { locked.contains(step.key) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isDone {
                doneHeader
                children
            } else {
                toggle
                rounds
                openPart
            }
        }
        .padding(12)
        .background(Theme.soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var doneHeader: some View {
        HStack(spacing: 8) {
            Text("Repeat")
                .font(.app(.subheadline, .heavy))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(step.repeatCount) times")
                .font(.app(.subheadline, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            DoneBadge()
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): repeat, \(step.repeatCount) times, Done")
        .accessibilityIdentifier(AccessibilityID.builderStep("\(place)", "done"))
    }

    @ViewBuilder private var openPart: some View {
        if cards.isOpen(step) {
            StepMoves(draft: $draft, key: step.key, place: "\(place)", label: label, locked: locked)
            notes
            children
        } else {
            Text(collapsed)
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
        }
    }

    private var label: String { "Step \(place)" }

    private var collapsed: String {
        let count = step.children.count
        let notes = step.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(count) \(count == 1 ? "step" : "steps")" + (notes.isEmpty ? "" : " · \(notes)")
    }

    private var binding: Binding<DraftStep> {
        Binding(get: { draft.step(step.key) ?? step }, set: { draft.update($0) })
    }

    private var toggle: some View {
        let isOpen = cards.isOpen(step)
        return Button {
            Keyboard.hide()
            cards.toggle(step)
        } label: {
            HStack {
                Text("Repeat")
                    .font(.app(.subheadline, .heavy))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.app(.footnote, .bold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): repeat")
        .accessibilityValue(isOpen ? "Open" : "Closed")
        .accessibilityIdentifier(AccessibilityID.builderStep("\(place)", "header"))
    }

    private var rounds: some View {
        HStack(spacing: 8) {
            stepper("minus", label: "Fewer rounds of \(label)", field: "fewer", by: -1)
            TextField("", text: binding.repeatCount)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.app(.subheadline, .heavy).monospacedDigit())
                .frame(width: 64)
                .frame(minHeight: 44)
                .background(Theme.cell, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel("\(label): repeat count")
                .accessibilityIdentifier(AccessibilityID.builderStep("\(place)", "count"))
            stepper("plus", label: "More rounds of \(label)", field: "more", by: 1)
            Text("times")
                .font(.app(.caption, .bold))
                .foregroundStyle(Theme.muted)
        }
    }

    private func stepper(_ symbol: String, label: String, field: String, by delta: Int) -> some View {
        Button {
            Keyboard.hide()
            var changed = binding.wrappedValue
            changed.changeRounds(by: delta)
            draft.update(changed)
        } label: {
            Image(systemName: symbol)
                .font(.app(.body, .bold))
                .foregroundStyle(Theme.foreground)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(AccessibilityID.builderStep("\(place)", field))
    }

    private var notes: some View {
        BuilderField(label: "Notes") {
            TextField("", text: binding.notes.limited(to: DraftStep.notesLimit))
                .builderInput()
                .accessibilityLabel("\(label): notes")
                .accessibilityIdentifier(AccessibilityID.builderStep("\(place)", "notes"))
        }
    }

    private var children: some View {
        VStack(alignment: .leading, spacing: 8) {
            if step.children.isEmpty {
                Text(
                    showsEmptyError
                        ? "A repeat needs at least one step. Add one, or move the step above or below into it."
                        : "No steps in this repeat yet. Add one, or move the step above or below into it."
                )
                .font(.app(.subheadline))
                .foregroundStyle(showsEmptyError ? Theme.danger : Theme.muted)
            }
            ForEach(Array(step.children.enumerated()), id: \.element.key) { index, inner in
                child(inner, index)
                    .padding(10)
                    .background(Theme.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if !isDone {
                addChild
            }
        }
        .padding(.leading, 8)
    }

    private var addChild: some View {
        Button {
            Keyboard.hide()
            if let key = draft.addChild(to: step.key) { cards.open(key) }
        } label: {
            Label("Add step to repeat", systemImage: "plus")
                .font(.app(.footnote, .heavy))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add step to \(label)")
        .accessibilityIdentifier(AccessibilityID.builderStep("\(place)", "addChild"))
    }
}

private struct DoneBadge: View {
    var body: some View {
        Text("Done")
            .font(.app(.caption2, .heavy))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.cell, in: Capsule())
    }
}
