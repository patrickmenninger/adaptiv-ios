import AdaptivKit
import SwiftUI

/// The steps of a cardio workout in progress: what is done in one line, the current one on the blue panel
/// with a big clock, and what comes next.
struct StepTrackerView: View {
    let log: SessionLog
    /// By step id, what the same step did last time.
    let last: [String: StepAverages]
    let edit: () -> Void
    /// The step's exercise can be chosen, in an "other" workout.
    var chooseExercise: (() -> Void)?

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize
    @State var showsDone = false

    private var sport: String? { log.cardio?.sport }
    private var paceUnit: PaceUnit { log.cardio?.paceUnit ?? .km }
    private var distanceUnit: DistanceUnit {
        UnitFormat.displayDistanceUnit(sport: sport, log.cardio?.distanceUnit ?? .km)
    }

    var body: some View {
        let intervals = log.intervals
        let index = log.currentStepIndex
        if intervals.indices.contains(index) {
            VStack(alignment: .leading, spacing: 0) {
                if index > 0 { done(intervals, index) }
                current(intervals, index).padding(.vertical, 6)
                ForEach(Array(intervals.enumerated().dropFirst(index + 1)), id: \.offset) { place, step in
                    row(step, place: place, isDone: false)
                }
                Button("Change the steps", action: edit)
                    .font(.dm(15, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 48)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(AccessibilityID.cardioEdit)
            }
        }
    }

    private func done(_ intervals: [Interval], _ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { showsDone.toggle() }
            } label: {
                HStack {
                    Text("\(index) \(index == 1 ? "step" : "steps") done").font(.dm(17))
                    Spacer()
                    (showsDone ? Icon.chevronUp : .chevronDown).view(18)
                }
                .foregroundStyle(Theme.muted)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsDone ? "Open" : "Closed")
            .accessibilityIdentifier(AccessibilityID.cardioStepsToggle)
            if showsDone {
                ForEach(Array(intervals.enumerated().prefix(index)), id: \.offset) { place, step in
                    row(step, place: place, isDone: true)
                }
            }
        }
    }

    private func row(_ step: Interval, place: Int, isDone: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(LiveSteps.shortName(step))
                .font(.dm(17, isDone ? .regular : .semibold))
                .foregroundStyle(isDone ? Theme.muted : Theme.foreground)
            Spacer(minLength: 8)
            Text(LiveSteps.shortDetail(step, unit: distanceUnit, paceUnit: paceUnit, sport: sport))
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.cardioRow(place + 1))
    }

    // MARK: - The current step

    private func current(_ intervals: [Interval], _ index: Int) -> some View {
        let step = intervals[index]
        let quiet = Color.white.opacity(0.78)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(step.movement ?? CardioPlan.stepTitle(step.stepType))
                    .font(.dm(22, .bold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(AccessibilityID.cardioNowTitle)
                Spacer(minLength: 8)
                Text(place(step, index, intervals.count))
                    .font(.dm(15))
                    .foregroundStyle(quiet)
                    .accessibilityIdentifier(AccessibilityID.cardioNowPlace)
            }
            clock(step)
            let values = values(step)
            if !values.isEmpty {
                ValueRow(values: values, color: .white, quiet: quiet).padding(.top, 6)
            }
            if let notes = step.notes, !notes.isEmpty {
                Text(notes).font(.dm(15)).foregroundStyle(quiet)
            }
            if let chooseExercise {
                Button(step.movement == nil ? "Choose exercise" : "Change exercise", action: chooseExercise)
                    .font(.dm(15, .semibold))
                    .frame(minHeight: 40)
                    .buttonStyle(.plain)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { BluePanel() }
        .padding(.horizontal, -12)
    }

    /// "2 of 3" within a repeat, else among all steps.
    private func place(_ step: Interval, _ index: Int, _ count: Int) -> String {
        if let rep = LiveSteps.rep(step) { return "\(rep.round) of \(rep.rounds)" }
        return "\(index + 1) of \(count)"
    }

    private func clock(_ step: Interval) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let since = log.tracker?.since.date
            let clock = StepClock(durationS: step.durationS, since: since, now: context.date)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    // Before the start, how long it will be.
                    Text(since == nil ? length(step) : clock.text)
                        .font(.dm(64, .light))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(caption(step, clock, isRunning: since != nil)).font(.dm(15)).foregroundStyle(.white.opacity(0.78))
                }
                if let duration = step.durationS, duration > 0 {
                    let part = since.map { min(1, max(0, context.date.timeIntervalSince($0) / Double(duration))) } ?? 0
                    GeometryReader { proxy in
                        Capsule().fill(.white.opacity(0.28)).overlay(alignment: .leading) {
                            Capsule().fill(.white).frame(width: proxy.size.width * part)
                        }
                    }
                    .frame(height: 5)
                    .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clock.label)
            .accessibilityValue(since == nil ? "Not started" : "\(clock.text), \(clock.caption)")
            .accessibilityIdentifier(AccessibilityID.cardioTimer)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func length(_ step: Interval) -> String {
        if let seconds = step.durationS { return SessionClock.clock(seconds) }
        let amount = LiveSteps.amount(step, unit: distanceUnit, sport: sport)
        return amount.isEmpty ? "0:00" : amount
    }

    private func caption(_ step: Interval, _ clock: StepClock, isRunning: Bool) -> String {
        guard isRunning else { return "tap Start when you are ready" }
        if clock.isOver { return "over" }
        let amount = LiveSteps.amount(step, unit: distanceUnit, sport: sport)
        if step.durationS != nil { return "left of \(LiveSteps.shortLength(step, unit: distanceUnit, sport: sport))" }
        return amount.isEmpty ? "in this step" : "for \(amount)"
    }

    private func values(_ step: Interval) -> [LabelledValue] {
        var values = step.targets.map { StepItem.target($0, paceUnit: paceUnit) }
        if let text = last[String(step.key.prefix(36))]?.text(sport: sport, paceUnit: paceUnit) {
            values.append(LabelledValue(value: text, label: "last time"))
        }
        return values
    }
}
