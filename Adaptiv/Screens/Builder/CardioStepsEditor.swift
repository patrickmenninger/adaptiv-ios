import AdaptivKit
import SwiftUI

/// Which step cards are open. Repeats start open, other steps closed.
struct StepCards: Equatable {
    private var states: [UUID: Bool] = [:]

    func isOpen(_ step: DraftStep) -> Bool {
        states[step.key] ?? step.isRepeat
    }

    mutating func toggle(_ step: DraftStep) {
        states[step.key] = !isOpen(step)
    }

    mutating func open(_ key: UUID) {
        states[key] = true
    }

    /// So that the field at fault can be seen.
    mutating func openAll(_ steps: [DraftStep]) {
        for step in steps {
            states[step.key] = true
            openAll(step.children)
        }
    }
}

/// The content of a cardio workout: the preview, every step with its moves, and the two add buttons.
struct CardioStepsEditor: View {
    @Binding var draft: CardioDraft
    @Binding var cards: StepCards
    let units: Units
    let showsEmptyRepeatError: Bool
    let movementName: (UUID) -> String
    /// The step's key and its name.
    let chooseMovement: (UUID, String) -> Void
    /// Done steps of a running workout: shown, and not changed.
    var locked: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading
            preview
            if draft.steps.isEmpty {
                Text("No steps yet. Add one below.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            // A plain stack, so that every card exists; bound by key, not by place.
            ForEach(Array(draft.steps.enumerated()), id: \.element.key) { index, step in
                if step.isRepeat {
                    repeatCard(step, place: index + 1)
                } else {
                    stepCard(step, place: "\(index + 1)", label: "Step \(index + 1)", isChild: false)
                        .padding(12)
                        .card()
                }
            }
            HStack(spacing: 10) {
                addButton("Add step", identifier: AccessibilityID.builderAddStep) {
                    cards.open(draft.addStep(.active))
                }
                addButton("Add repeat", identifier: AccessibilityID.builderAddRepeat) {
                    cards.open(draft.addStep(.repeat))
                }
            }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Steps")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(draft.totalLine)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
                .accessibilityIdentifier(AccessibilityID.builderTotal)
            if let typed = draft.typedDurationS {
                Text(
                    "Your planned duration (\(DurationText.format(seconds: typed))) is used instead of the step total."
                )
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            }
        }
    }

    @ViewBuilder private var preview: some View {
        let steps = draft.previewSteps(units: units)
        if !steps.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                StructureChartView(
                    layout: StructureChart.layout(steps, plannedTotalS: draft.typedDurationS),
                    labels: StructureChart.AxisLabels(start: nil, middle: nil, end: nil),
                    color: WorkoutStyle.color(draft.sport.rawValue), showsCaption: false)
                Text("Preview updates as you edit")
                    .font(.app(.caption2, .bold))
                    .foregroundStyle(Theme.muted2)
                if let summary = CardioDraft.previewSummary(
                    CardioDraft.previewTotals(steps), sport: draft.sport, unit: units.distance)
                {
                    Text(summary)
                        .font(.app(.caption, .bold).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                        .accessibilityIdentifier(AccessibilityID.builderPreview)
                }
            }
        }
    }

    private func repeatCard(_ step: DraftStep, place: Int) -> some View {
        CardioRepeatCard(
            draft: $draft, cards: $cards, step: step, place: place, showsEmptyError: showsEmptyRepeatError,
            locked: locked
        ) { child, index in
            stepCard(child, place: "\(place).\(index + 1)", label: "Step \(place), step \(index + 1)", isChild: true)
        }
    }

    private func stepCard(_ step: DraftStep, place: String, label: String, isChild: Bool) -> CardioStepCard {
        let movement = draft.sport == .other ? step.exerciseId.map(movementName) : nil
        return CardioStepCard(
            draft: $draft, cards: $cards, step: step, place: place, label: label, isChild: isChild,
            units: units, movement: movement, chooseMovement: { chooseMovement(step.key, label) }, locked: locked)
    }

    private func addButton(_ text: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            Keyboard.hide()
            action()
        } label: {
            Label(text, systemImage: "plus")
                .font(.app(.subheadline, .semibold))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
