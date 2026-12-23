import AdaptivKit
import SwiftUI

/// Everything about one step that is not a repeat.
struct StepFields: View {
    @Binding var step: DraftStep
    let place: String
    let label: String
    let isChild: Bool
    let sport: Sport
    let units: Units
    let movement: String?
    let chooseMovement: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            type
            distance
            duration
            if sport == .other {
                exercise
            }
            BuilderField(label: "Notes") {
                TextField("", text: $step.notes.limited(to: DraftStep.notesLimit))
                    .builderInput()
                    .accessibilityLabel("\(label): notes")
                    .accessibilityIdentifier(AccessibilityID.builderStep(place, "notes"))
            }
            // Bound by key: a field may still be asked after its target was removed.
            ForEach(Array(step.targets.enumerated()), id: \.element.key) { index, target in
                TargetFields(
                    target: binding(to: target), place: place, label: label, number: index + 1,
                    count: step.targets.count, pace: units.pace,
                    remove: { step.targets.removeAll { $0.key == target.key } })
            }
            addTarget
        }
    }

    private func binding(to target: DraftTarget) -> Binding<DraftTarget> {
        Binding(
            get: { step.targets.first { $0.key == target.key } ?? target },
            set: { value in
                if let index = step.targets.firstIndex(where: { $0.key == target.key }) {
                    step.targets[index] = value
                }
            })
    }

    /// A step inside a repeat cannot be a repeat.
    private var types: [ServerValue<StepType>] {
        var types: [StepType] = [.warmup, .active, .recovery, .cooldown, .rest]
        if !isChild { types.insert(.repeat, at: 4) }
        let known = types.map { ServerValue<StepType>.known($0) }
        return known.contains(step.stepType) ? known : known + [step.stepType]
    }

    private var type: some View {
        BuilderField(label: "Type") {
            Picker("\(label): type", selection: $step.stepType) {
                ForEach(types, id: \.self) { value in
                    Text(CardioPlan.stepTypeLabel(value.rawValue)).tag(value)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityIdentifier(AccessibilityID.builderStep(place, "type"))
        }
    }

    private var distance: some View {
        let title = CardioDraft.distanceLabel(sport, units.distance)
        return BuilderField(label: title) {
            TextField("", text: $step.distance)
                .keyboardType(.decimalPad)
                .builderInput()
                .accessibilityLabel("\(label): \(title)")
                .accessibilityIdentifier(AccessibilityID.builderStep(place, "distance"))
        }
    }

    private var duration: some View {
        BuilderField(label: "Duration (m:ss)") {
            DigitsField(text: $step.duration, isTime: true)
                .builderInput()
                .accessibilityLabel("\(label): duration")
                .accessibilityIdentifier(AccessibilityID.builderStep(place, "duration"))
        }
    }

    private var exercise: some View {
        BuilderField(label: "Exercise (optional)") {
            Menu {
                Button("None (no specific exercise)") { step.exerciseId = nil }
                Button(movement == nil ? "Choose from list…" : "Change exercise…", action: chooseMovement)
            } label: {
                HStack {
                    Text(movement ?? "None (no specific exercise)")
                        .foregroundStyle(Theme.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.up.chevron.down")
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .builderInput()
            }
            .accessibilityLabel("\(label): exercise, \(movement ?? "none")")
            .accessibilityIdentifier(AccessibilityID.builderStep(place, "exercise"))
        }
    }

    private var addTarget: some View {
        Button {
            Keyboard.hide()
            step.targets.append(DraftTarget())
        } label: {
            Label("Add target", systemImage: "plus")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.muted)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(step.targets.count >= CardioDraft.maxTargets)
        .accessibilityLabel("Add target to \(label)")
        .accessibilityIdentifier(AccessibilityID.builderStep(place, "addTarget"))
    }
}

/// A target's metric and its two values.
private struct TargetFields: View {
    @Binding var target: DraftTarget
    let place: String
    let label: String
    let number: Int
    let count: Int
    let pace: PaceUnit
    let remove: () -> Void

    private static let metrics: [TargetMetric] = [.hrZone, .hrBpm, .powerW, .cadenceRpm, .paceSPerKm, .rpe]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            metric
            HStack(spacing: 8) {
                value($target.low, name: "Low", field: "low")
                Text("–")
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
                value($target.high, name: "High", field: "high")
            }
        }
    }

    private var title: String { count > 1 ? "Target \(number)" : "Target" }

    private var header: some View {
        HStack {
            Text(target.isPace ? "\(title) (/\(pace.rawValue))" : title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Keyboard.hide()
                remove()
            } label: {
                Text("Remove")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.muted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove target \(number) of \(label)")
            .accessibilityIdentifier(AccessibilityID.builderStep(place, "target.\(number).remove"))
        }
    }

    private var metric: some View {
        Picker("\(label): target \(number)", selection: chosen) {
            ForEach(Self.metrics, id: \.self) { value in
                Text(DraftTarget.label(value, pace: pace)).tag(ServerValue<TargetMetric>.known(value))
            }
            if target.metric.value == nil {
                Text(target.metric.rawValue).tag(target.metric)
            }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityIdentifier(AccessibilityID.builderStep(place, "target.\(number).metric"))
    }

    /// Crossing between pace and the other metrics clears the values.
    private var chosen: Binding<ServerValue<TargetMetric>> {
        Binding(
            get: { target.metric },
            set: { if let value = $0.value { target.setMetric(value) } })
    }

    private func value(_ text: Binding<String>, name: String, field: String) -> some View {
        DigitsField(text: text, isTime: target.isPace)
            .multilineTextAlignment(.center)
            .builderInput()
            .accessibilityLabel("\(name), target \(number) of \(label)")
            .accessibilityIdentifier(AccessibilityID.builderStep(place, "target.\(number).\(field)"))
    }
}

/// A number field; a time (duration or pace) fills from the right as digits are typed.
private struct DigitsField: View {
    @Binding var text: String
    let isTime: Bool

    var body: some View {
        TextField(isTime ? "0:00" : "", text: $text)
            .keyboardType(isTime ? .numberPad : .decimalPad)
            .monospacedDigit()
            .onChange(of: text) { _, new in
                guard isTime else { return }
                let shown = DurationTyping.text(new)
                if shown != new { text = shown }
            }
    }
}
