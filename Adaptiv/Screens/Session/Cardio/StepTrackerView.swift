import AdaptivKit
import SwiftUI

/// Run, bike and other: the NOW block, the targets, the progress chart and the step list.
struct StepTrackerView: View {
    let log: SessionLog
    /// Why there will be no alert at the end of a timed step.
    let alertNote: String?
    let edit: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize
    @State var isListOpen = true

    private var sport: String? { log.cardio?.sport }
    private var paceUnit: PaceUnit { log.cardio?.paceUnit ?? .km }
    private var distanceUnit: DistanceUnit {
        UnitFormat.displayDistanceUnit(sport: sport, log.cardio?.distanceUnit ?? .km)
    }

    var body: some View {
        let intervals = log.intervals
        let index = log.currentStepIndex
        if intervals.indices.contains(index) {
            VStack(alignment: .leading, spacing: 16) {
                now(intervals, index)
                progress(intervals, index)
                list(intervals, index)
            }
        }
    }

    // MARK: - Now

    private func now(_ intervals: [Interval], _ index: Int) -> some View {
        let step = intervals[index]
        let subline = LiveSteps.subline(step, unit: distanceUnit, sport: sport)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("NOW")
                    .font(.app(.caption, .heavy))
                    .foregroundStyle(Theme.accentText)
                Spacer()
                Text(LiveSteps.place(intervals, index: index))
                    .font(.app(.caption, .bold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier(AccessibilityID.cardioNowPlace)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(LiveSteps.title(step, sport: sport, unit: distanceUnit))
                    .font(.app(.largeTitle, .heavy))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityIdentifier(AccessibilityID.cardioNowTitle)
                Text(subline.isEmpty ? LiveSteps.kindLabel(step) : subline)
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.muted)
            }
            timer(step)
            if let alertNote, log.tracker != nil, step.durationS != nil {
                Text(alertNote)
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier(AccessibilityID.cardioNote)
            }
            targets(step)
            if let notes = step.notes, !notes.isEmpty {
                Text(notes)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func timer(_ step: Interval) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let clock = StepClock(durationS: step.durationS, since: log.tracker?.since.date, now: context.date)
            VStack(alignment: .leading, spacing: 0) {
                Text(clock.text)
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy).monospacedDigit())
                    .foregroundStyle(clock.isOver ? Theme.accentText : Theme.foreground)
                Text(clock.caption)
                    .font(.app(.caption, .bold))
                    .foregroundStyle(Theme.muted2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clock.label)
            .accessibilityValue("\(clock.text), \(clock.caption)")
            .accessibilityIdentifier(AccessibilityID.cardioTimer)
        }
    }

    @ViewBuilder private func targets(_ step: Interval) -> some View {
        let pace = step.targets.first { $0.metric == .paceSPerKm }
        let zone = step.targets.first { $0.metric == .hrZone }
        let power = step.targets.first { $0.metric == .powerW }
        let cadence = step.targets.first { $0.metric == .cadenceRpm }
        let isBike = sport == "bike"
        let shown = isBike ? [pace, zone, power, cadence].compactMap { $0 } : [pace].compactMap { $0 }
        let others = step.targets.filter { !shown.contains($0) }
        if isBike {
            zones(zone)
            if let power {
                strip("Power", range(power), "W", AccessibilityID.cardioTargetPower)
            }
            if let cadence {
                strip("Cadence", range(cadence), "rpm", AccessibilityID.cardioTargetCadence)
            }
        } else if let pace {
            let high = pace.high == pace.low ? "" : "–\(UnitFormat.paceToInput(pace.high, paceUnit))"
            strip(
                "Target pace", "\(UnitFormat.paceToInput(pace.low, paceUnit))\(high)", "/\(paceUnit.rawValue)",
                AccessibilityID.cardioTargetPace)
        }
        if !others.isEmpty {
            Text(others.map { LiveSteps.formatTarget($0, paceUnit: paceUnit) }.joined(separator: " · "))
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        }
    }

    private func range(_ target: PlanTarget) -> String {
        let low = LoggerText.number(target.low)
        return target.low == target.high ? low : "\(low)–\(LoggerText.number(target.high))"
    }

    private func zones(_ target: PlanTarget?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("HEART-RATE ZONE")
                .font(.app(.caption2, .heavy))
                .foregroundStyle(Theme.structureText)
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { zone in
                    let isOn = target.map { Double(zone) >= $0.low && Double(zone) <= $0.high } ?? false
                    Text("Z\(zone)")
                        .font(.app(.subheadline, .bold))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(isOn ? Color.white : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(isOn ? Theme.structure : Theme.cell, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(12)
        .background(Theme.structure.opacity(0.2), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.map { "Target zone \(range($0))" } ?? "No zone target")
        .accessibilityIdentifier(AccessibilityID.cardioZones)
    }

    private func strip(_ label: String, _ value: String, _ unit: String, _ id: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.app(.subheadline, .bold))
                .foregroundStyle(Theme.structureText)
            Spacer()
            Text(value)
                .font(.app(.title3, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            Text(unit)
                .font(.app(.caption, .bold))
                .foregroundStyle(Theme.muted)
        }
        .padding(12)
        .background(Theme.structure.opacity(0.2), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value) \(unit)")
        .accessibilityIdentifier(id)
    }

    // MARK: - Progress and list

    private func progress(_ intervals: [Interval], _ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Progress")
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("live pace is on your watch")
                    .font(.app(.caption2, .bold))
                    .foregroundStyle(Theme.muted2)
            }
            StructureChartView(
                layout: StructureChart.layout(
                    intervals.map(StructureChart.Step.init), height: 70,
                    plannedTotalS: log.steps == nil ? log.cardio?.plannedDurationS.map(Double.init) : nil),
                labels: StructureChart.AxisLabels(start: nil, middle: nil, end: nil),
                color: WorkoutStyle.color(sport ?? "other"), showsCaption: false,
                states: LiveSteps.states(total: intervals.count, index: index))
        }
    }

    @ViewBuilder private func list(_ intervals: [Interval], _ index: Int) -> some View {
        if let window = LiveSteps.window(total: intervals.count, index: index) {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    isListOpen.toggle()
                } label: {
                    HStack {
                        Text("Steps")
                            .font(.app(.headline))
                            .foregroundStyle(Theme.foreground)
                        Spacer()
                        Text("\(window.doneCount) of \(intervals.count) done")
                            .font(.app(.caption, .bold))
                            .foregroundStyle(Theme.muted)
                        Image(systemName: isListOpen ? "chevron.up" : "chevron.down")
                            .font(.app(.footnote, .bold))
                            .foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(isListOpen ? "Open" : "Closed")
                .accessibilityIdentifier(AccessibilityID.cardioStepsToggle)
                if isListOpen {
                    rows(window, intervals)
                }
                Button("Edit", action: edit)
                    .font(.app(.subheadline, .bold))
                    .foregroundStyle(Theme.muted)
                    .underline()
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.cardioEdit)
            }
        }
    }

    @ViewBuilder private func rows(_ window: StepWindow, _ intervals: [Interval]) -> some View {
        if window.earlier > 0 {
            Text("\(window.earlier) earlier \(window.earlier == 1 ? "step" : "steps") done")
                .font(.app(.caption))
                .foregroundStyle(Theme.muted2)
        }
        ForEach(window.done, id: \.self) { place in
            row(intervals, place, state: .done)
        }
        row(intervals, window.current, state: .current)
        ForEach(window.next, id: \.self) { place in
            row(intervals, place, state: .todo)
        }
        if window.more > 0, let last = intervals.last {
            Text("+ \(window.more) more · ends with \(LiveSteps.lastLabel(last, sport: sport, unit: distanceUnit))")
                .font(.app(.caption))
                .foregroundStyle(Theme.muted2)
        }
    }

    private func row(_ intervals: [Interval], _ place: Int, state: StepState) -> some View {
        let step = intervals[place]
        let name = LiveSteps.rowName(step, sport: sport, unit: distanceUnit)
        let symbol =
            switch state {
            case .done: "checkmark.circle.fill"
            case .current: "circle.inset.filled"
            case .todo: "circle"
            }
        let status =
            switch state {
            case .done: "Done"
            case .current: "Current step"
            case .todo: ""
            }
        return TimelineView(.periodic(from: .now, by: 1)) { context in
            let detail =
                state == .current
                ? StepClock(durationS: step.durationS, since: log.tracker?.since.date, now: context.date).row
                : LiveSteps.rowDetail(step, unit: distanceUnit, paceUnit: paceUnit, sport: sport)
            let spoken = [status, name, detail].filter { !$0.isEmpty }.joined(separator: ", ")
            let layout =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(spacing: 10))
            layout {
                Image(systemName: symbol)
                    .foregroundStyle(state == .todo ? Theme.line : Theme.accentText)
                    .accessibilityHidden(true)
                Text(name)
                    .font(.app(.subheadline, state == .done ? .semibold : .heavy))
                    .foregroundStyle(state == .done ? Theme.muted : Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(detail)
                    .font(.app(.footnote, .bold).monospacedDigit())
                    .foregroundStyle(state == .current ? Theme.accentText : Theme.muted)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 8)
            .background(
                state == .current ? Theme.accent.opacity(0.12) : Color.clear,
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier(AccessibilityID.cardioRow(place + 1))
        }
    }
}
