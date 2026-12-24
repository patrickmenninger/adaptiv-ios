import AdaptivKit
import SwiftUI

/// What the step list needs besides the steps.
struct StepContext {
    let units: Units
    let sport: Sport
    var movementName: (UUID) -> String = { _ in "" }
    /// "Last time 24 kg × 15"; nil while that is not known.
    var lastText: (UUID) -> String? = { _ in nil }
    /// The step's key and its name.
    var chooseMovement: (UUID, String) -> Void = { _, _ in }
    /// Opens "Add a step" for the repeat with this key.
    var addToRepeat: (UUID) -> Void = { _ in }
    /// Done steps of a running workout: shown, and not changed.
    var locked: Set<UUID> = []
    var showsEmptyRepeatError = false
}

/// Every step of a cardio workout, to fill in and move about.
struct StepList: View {
    @Binding var draft: CardioDraft
    let context: StepContext

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A plain stack, so that every step exists; bound by key, not by place.
            ForEach(Array(draft.steps.enumerated()), id: \.element.key) { index, step in
                if step.isRepeat {
                    RepeatSection(draft: $draft, step: step, place: index + 1, context: context)
                } else {
                    StepSection(draft: $draft, step: step, place: "\(index + 1)", context: context)
                        .overlay(alignment: .top) { Hairline() }
                }
            }
        }
    }
}

/// The items every step and repeat has.
private struct StepMenuItems: View {
    @Binding var draft: CardioDraft
    let key: UUID
    let locked: Set<UUID>

    var body: some View {
        Button("Move up", systemImage: "arrow.up") { draft.shift(key, by: -1) }
            .disabled(!draft.canShift(key, by: -1, locked: locked))
        Button("Move down", systemImage: "arrow.down") { draft.shift(key, by: 1) }
            .disabled(!draft.canShift(key, by: 1, locked: locked))
        Button("Duplicate", systemImage: "plus.square.on.square") { draft.duplicate(key) }
    }
}

private struct StepNote: View {
    @Binding var text: String
    let label: String
    let identifier: String

    var body: some View {
        TextField(text: $text.limited(to: DraftStep.notesLimit), axis: .vertical) {
            Text("Note for this step").foregroundStyle(Theme.placeholder)
        }
        .font(.dm(16))
        .lineLimit(1...6)
        .frame(minHeight: 36)
        .accessibilityLabel("\(label), note")
        .accessibilityIdentifier(identifier)
    }
}

/// A repeat: how often, and its steps beside a line in the sport's colour.
private struct RepeatSection: View {
    @Binding var draft: CardioDraft
    let step: DraftStep
    /// Its place from 1.
    let place: Int
    let context: StepContext
    @State private var isNoted = false

    init(draft: Binding<CardioDraft>, step: DraftStep, place: Int, context: StepContext) {
        _draft = draft
        self.step = step
        self.place = place
        self.context = context
    }

    private var isDone: Bool { context.locked.contains(step.key) }
    private var id: String { "\(place)" }
    private var showsNote: Bool { isNoted || !step.notes.isEmpty }
    /// A field may still be asked after its step was removed.
    private var binding: Binding<DraftStep> {
        Binding(get: { draft.step(step.key) ?? step }, set: { draft.update($0) })
    }

    var body: some View {
        HStack(spacing: 15) {
            RoundedRectangle(cornerRadius: 1.5).fill(WorkoutStyle.color(context.sport.rawValue)).frame(width: 3)
            VStack(alignment: .leading, spacing: 0) {
                if isDone {
                    HStack {
                        Text("Repeat \(step.repeatCount) times").font(.dm(15, .semibold)).foregroundStyle(Theme.muted)
                        Spacer()
                        Text("Done").font(.dm(14)).foregroundStyle(Theme.muted)
                    }
                    .frame(minHeight: 44)
                } else {
                    header
                    if showsNote {
                        StepNote(
                            text: binding.notes, label: "Repeat \(place)",
                            identifier: AccessibilityID.builderStep(id, "notes"))
                    }
                }
                if step.children.isEmpty {
                    Text("A repeat needs at least one step.")
                        .font(.dm(14))
                        .foregroundStyle(context.showsEmptyRepeatError ? Theme.danger : Theme.muted)
                }
                ForEach(Array(step.children.enumerated()), id: \.element.key) { index, child in
                    StepSection(draft: $draft, step: child, place: "\(place).\(index + 1)", context: context)
                        .overlay(alignment: .top) { if index > 0 { Hairline() } }
                }
                if !isDone {
                    Button("Add a step to the repeat") {
                        Keyboard.hide()
                        context.addToRepeat(step.key)
                    }
                    .font(.dm(15, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.builderStep(id, "addChild"))
                }
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Hairline() }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text("Repeat").font(.dm(15, .semibold)).foregroundStyle(Theme.muted).padding(.trailing, 4)
            StepperButton(
                icon: .minus, label: "One round fewer", identifier: AccessibilityID.builderStep(id, "fewer"), size: 32
            ) { change(-1) }
            Text(step.repeatCount.isEmpty ? "–" : step.repeatCount)
                .font(.dm(20, .light))
                .monospacedDigit()
                .frame(minWidth: 26)
                .accessibilityLabel("\(step.repeatCount) times")
                .accessibilityIdentifier(AccessibilityID.builderStep(id, "count"))
            StepperButton(
                icon: .plus, label: "One round more", identifier: AccessibilityID.builderStep(id, "more"), size: 32
            ) { change(1) }
            Text(step.repeatCount == "1" ? "time" : "times")
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.muted)
                .padding(.leading, 4)
            Spacer(minLength: 0)
            MoreMenu(label: "Repeat \(place), options", identifier: AccessibilityID.builderStep(id, "menu")) {
                StepMenuItems(draft: $draft, key: step.key, locked: context.locked)
                Button(showsNote ? "Remove note" : "Add a note", systemImage: "note.text") {
                    isNoted = !showsNote
                    if !isNoted { binding.wrappedValue.notes = "" }
                }
                Button("Remove repeat", systemImage: "trash", role: .destructive) { draft.remove(step.key) }
                    .disabled(!draft.canRemove(step.key, locked: context.locked))
            }
        }
    }

    private func change(_ delta: Int) {
        var changed = binding.wrappedValue
        changed.changeRounds(by: delta)
        draft.update(changed)
    }
}

/// One step that is not a repeat: how long, and what to aim at.
private struct StepSection: View {
    @Binding var draft: CardioDraft
    /// As it is now; changes go through the draft by key.
    let step: DraftStep
    /// "1", or "2.1" inside a repeat.
    let place: String
    let context: StepContext
    @State private var isNoted = false
    /// Chosen while both are empty.
    @State private var prefersDistance = false

    init(draft: Binding<CardioDraft>, step: DraftStep, place: String, context: StepContext) {
        _draft = draft
        self.step = step
        self.place = place
        self.context = context
    }

    /// A field may still be asked after its step was removed.
    private var binding: Binding<DraftStep> {
        Binding(get: { draft.step(step.key) ?? step }, set: { draft.update($0) })
    }

    private var movement: String? { context.sport == .other ? step.exerciseId.map(context.movementName) : nil }
    private var name: String { movement ?? CardioPlan.stepTitle(step.stepType.rawValue) }
    /// For VoiceOver, which reads the fields one by one.
    private var spoken: String { "Step \(place), \(name)" }
    private var isPlainRest: Bool { step.stepType.value == .rest && step.distance.isEmpty && step.targets.isEmpty }
    private var showsNote: Bool { isNoted || !step.notes.isEmpty }

    var body: some View {
        if context.locked.contains(step.key) {
            done
        } else {
            editor
        }
    }

    private var done: some View {
        let summary = draft.summary(of: step, units: context.units, movement: movement)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.dm(18, .bold)).foregroundStyle(Theme.muted)
                Text(summary.detail).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            Text("Done").font(.dm(14)).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.builderStep(place, "done"))
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(name)
                    .font(.dm(18, .bold))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.builderStep(place, "header"))
                if isPlainRest { timeField }
                menu
            }
            if context.sport == .other, step.stepType.value == .active || step.exerciseId != nil { exercise }
            if !isPlainRest { amounts }
            if showsNote {
                StepNote(text: binding.notes, label: spoken, identifier: AccessibilityID.builderStep(place, "notes"))
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    // MARK: - Menu

    private var menu: some View {
        MoreMenu(label: "\(spoken), options", identifier: AccessibilityID.builderStep(place, "menu")) {
            StepMenuItems(draft: $draft, key: step.key, locked: context.locked)
            Picker(selection: binding.stepType) {
                ForEach(types, id: \.self) { Text(CardioPlan.stepTitle($0.rawValue)).tag($0) }
            } label: {
                Label("Change type", systemImage: "arrow.triangle.2.circlepath")
            }
            .pickerStyle(.menu)
            Button(showsNote ? "Remove note" : "Add a note", systemImage: "note.text") {
                isNoted = !showsNote
                if !isNoted { binding.wrappedValue.notes = "" }
            }
            if step.exerciseId != nil {
                Button("Clear exercise", systemImage: "xmark") { binding.wrappedValue.exerciseId = nil }
            }
            Button("Remove step", systemImage: "trash", role: .destructive) { draft.remove(step.key) }
                .disabled(!draft.canRemove(step.key, locked: context.locked))
        }
    }

    private var types: [ServerValue<StepType>] {
        let known = [StepType.warmup, .active, .recovery, .rest, .cooldown].map { ServerValue<StepType>.known($0) }
        return known.contains(step.stepType) ? known : known + [step.stepType]
    }

    private var exercise: some View {
        HStack(spacing: 6) {
            Button(step.exerciseId == nil ? "Choose exercise" : "Change exercise") {
                Keyboard.hide()
                context.chooseMovement(step.key, name)
            }
            .font(.dm(14, .medium))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 36)
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.builderStep(place, "exercise"))
            if let last = step.exerciseId.flatMap(context.lastText) {
                Text(last).font(.dm(14)).foregroundStyle(Theme.muted).lineLimit(1)
            }
        }
    }

    // MARK: - Amounts

    /// The time or the distance, and the target beside it. A coach's plan may have both, or more targets.
    private var amounts: some View {
        let hasBoth = !step.duration.isEmpty && !step.distance.isEmpty
        return Grid(alignment: .topLeading, horizontalSpacing: 8, verticalSpacing: 4) {
            GridRow {
                if hasBoth {
                    amount(isDistance: false)
                    amount(isDistance: true)
                } else {
                    amount(isDistance: !step.distance.isEmpty || (step.duration.isEmpty && prefersDistance))
                    target(step.targets.first, 1)
                }
            }
            // Bound by key: a field may still be asked after its target was removed.
            ForEach(Array(step.targets.enumerated().dropFirst(hasBoth ? 0 : 1)), id: \.element.key) { index, item in
                GridRow {
                    Color.clear.frame(width: 1, height: 1)
                    target(item, index + 1)
                }
            }
        }
        .padding(.top, 2)
    }

    private func amount(isDistance: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if isDistance {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    AmountField(
                        text: binding.distance, kind: .number, isMarked: true, label: "\(spoken), distance",
                        identifier: AccessibilityID.builderStep(place, "distance"))
                    Text(CardioDraft.distanceUnit(context.sport, context.units.distance).rawValue)
                        .font(.dm(14))
                        .foregroundStyle(Theme.muted)
                }
            } else {
                timeField
            }
            Menu {
                Button("Time") { setBy(distance: false) }
                Button("Distance") { setBy(distance: true) }
            } label: {
                BlueChoice(text: isDistance ? "distance" : "time")
            }
            .accessibilityLabel("\(spoken), set by \(isDistance ? "distance" : "time")")
            .accessibilityIdentifier(AccessibilityID.builderStep(place, "by"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var timeField: some View {
        AmountField(
            text: binding.duration, kind: .time, prompt: "0:00", isMarked: true, label: "\(spoken), time",
            identifier: AccessibilityID.builderStep(place, "duration"))
    }

    private func setBy(distance: Bool) {
        prefersDistance = distance
        var changed = binding.wrappedValue
        if distance { changed.duration = "" } else { changed.distance = "" }
        draft.update(changed)
    }

    private func target(_ target: DraftTarget?, _ number: Int) -> some View {
        TargetSection(
            target: Binding(
                get: { target.flatMap { shown in binding.wrappedValue.targets.first { $0.key == shown.key } } },
                set: { new in
                    var changed = binding.wrappedValue
                    let index = changed.targets.firstIndex { $0.key == target?.key }
                    switch (index, new) {
                    case (let index?, let new?): changed.targets[index] = new
                    case (let index?, nil): changed.targets.remove(at: index)
                    case (nil, let new?): changed.targets.append(new)
                    case (nil, nil): break
                    }
                    draft.update(changed)
                }),
            sport: context.sport, pace: context.units.pace.forSport(context.sport.rawValue), spoken: spoken,
            id: "\(place).\(number)"
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What a step aims at: "Zone 2", "4:50–5:00", or nothing.
private struct TargetSection: View {
    @Binding var target: DraftTarget?
    let sport: Sport
    let pace: PaceUnit
    let spoken: String
    let id: String

    private var metric: TargetMetric? { target?.metric.value }
    private var kind: AmountKind {
        switch metric {
        case .paceSPerKm: .time
        case .hrZone: .zone
        case .rpe: .number
        default: .whole
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let target {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    if metric == .hrZone { big("Zone ") }
                    field(\.low, prompt: "min", label: "lowest", field: "low")
                    big(!target.low.isEmpty && target.high.isEmpty ? " " : "–")
                        .foregroundStyle(target.low.isEmpty || target.high.isEmpty ? Theme.placeholder : Theme.foreground)
                    field(\.high, prompt: target.low.isEmpty ? "max" : "to", label: "highest", field: "high")
                }
                .lineLimit(1)
            } else {
                big("None").foregroundStyle(Theme.placeholder).frame(minHeight: 34)
            }
            Menu {
                ForEach(metrics, id: \.self) { value in
                    Button(Self.title(value)) { target = DraftTarget(metric: .known(value)) }
                }
                Button("No target") { target = nil }
            } label: {
                BlueChoice(text: name)
            }
            .accessibilityLabel("\(spoken), target: \(name)")
            .accessibilityIdentifier(AccessibilityID.builderStep(id, "metric"))
        }
    }

    private func big(_ text: String) -> Text { Text(text).font(.dm(23, .light)) }

    private func field(
        _ value: WritableKeyPath<DraftTarget, String>, prompt: String, label: String, field: String
    ) -> some View {
        AmountField(
            text: Binding(
                get: { target?[keyPath: value] ?? "" },
                set: { text in if target != nil { target?[keyPath: value] = text } }),
            kind: kind, prompt: prompt, label: "\(spoken), \(label) \(name)",
            identifier: AccessibilityID.builderStep(id, field))
    }

    private var name: String {
        switch metric {
        case .hrZone: "heart rate"
        case .hrBpm: "bpm"
        case .powerW: "watts"
        case .cadenceRpm: "rpm"
        case .paceSPerKm: "pace per \(pace.rawValue)"
        case .rpe: "effort"
        case nil: target?.metric.rawValue ?? "target"
        }
    }

    private static func title(_ metric: TargetMetric) -> String {
        switch metric {
        case .hrZone: "Heart rate zone"
        case .hrBpm: "Heart rate, bpm"
        case .powerW: "Power, watts"
        case .cadenceRpm: "Cadence, rpm"
        case .paceSPerKm: "Pace"
        case .rpe: "Effort"
        }
    }

    /// No effort by feel in cardio.
    private var metrics: [TargetMetric] {
        switch sport {
        case .run: [.paceSPerKm, .hrZone, .hrBpm, .powerW, .cadenceRpm]
        case .bike: [.powerW, .hrZone, .hrBpm, .cadenceRpm]
        case .swim: [.paceSPerKm, .hrZone, .hrBpm]
        case .other: [.hrZone, .hrBpm, .paceSPerKm, .powerW, .cadenceRpm]
        }
    }
}
