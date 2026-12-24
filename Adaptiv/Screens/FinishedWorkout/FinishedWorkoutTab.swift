import AdaptivKit
import SwiftUI

/// What was done: the web app's Workout tab of a finished session.
struct FinishedWorkoutTab: View {
    let workout: FinishedWorkout
    @Binding var openUnit: String?
    /// Nil where no results can be entered.
    let results: FinishedResultsModel?
    @Binding var isResultsOpen: Bool
    let saveResults: () -> Void
    // Not private, or the memberwise initializer would be.
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var repWidth: CGFloat = 30
    @ScaledMetric var paceWidth: CGFloat = 52
    @ScaledMetric var heartRateWidth: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch workout.content {
            case .strength(let strength):
                stats(strength.stats)
                records
                lines
                FinishedExerciseList(strength: strength, openUnit: $openUnit)
            case .cardio(let cardio):
                stats(cardio.summary, caption: cardio.summaryCaption)
                records
                if let structure = cardio.structure { structureSection(structure) }
                if let reps = cardio.reps { repsSection(reps) }
                lines
                if let steps = cardio.steps { stepsSection(steps, sport: cardio.sport) }
                resultsSection(cardio.results)
                if let results {
                    CardioResultsCard(
                        model: results, isOpen: $isResultsOpen,
                        title: results.saved == nil ? "Enter results" : "Edit results", save: saveResults)
                }
            }
            if let plan = workout.plan { planCard(plan) }
            if !workout.changes.isEmpty { changes }
            if !workout.recommendations.isEmpty { recommendations }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
    }

    private func section<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: title) { EmptyView() }
            rows()
        }
    }

    // MARK: - Summary

    private func stats(_ stats: [DoneStat], caption: String? = nil) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        let columns = layout {
            ForEach(stats) { stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.label)
                        .font(.app(.caption, .bold))
                        .foregroundStyle(Theme.muted2)
                    Text(stat.unit.isEmpty ? stat.value : "\(stat.value) \(stat.unit)")
                        .font(.app(.title3, .heavy).monospacedDigit())
                        .foregroundStyle(Theme.foreground)
                    if !stat.sub.isEmpty {
                        Text(stat.sub)
                            .font(.app(.caption))
                            .foregroundStyle(Theme.muted2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(stat))
            }
        }
        return VStack(alignment: .leading, spacing: 8) {
            columns
            if let caption {
                Text(caption)
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted2)
            }
        }
    }

    private func spoken(_ stat: DoneStat) -> String {
        let value = stat.value == SessionText.missing ? "no data" : stat.value
        var text = "\(stat.label): \(value)"
        if !stat.unit.isEmpty { text += " \(stat.unit)" }
        if !stat.sub.isEmpty { text += ", \(stat.sub)" }
        return text
    }

    @ViewBuilder private var records: some View {
        if let records = workout.records {
            VStack(alignment: .leading, spacing: 4) {
                SectionHeading(title: records.title) {
                    Text(records.source)
                        .font(.app(.caption, .bold))
                        .foregroundStyle(Theme.muted2)
                }
                RecordLineList(lines: records.lines, group: "session")
            }
        } else if workout.recordsUnreadable {
            NoticeView(tone: .warning, text: FinishedWorkout.recordsUnreadableText)
        }
    }

    @ViewBuilder private var lines: some View {
        if workout.started != nil || workout.endedEarly != nil {
            VStack(alignment: .leading, spacing: 8) {
                if let started = workout.started {
                    Text(started)
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                if let ended = workout.endedEarly {
                    Text(ended)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.foreground)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                }
            }
        }
    }

    // MARK: - Structure and steps

    private func structureSection(_ structure: FinishedCardio.Structure) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "Structure") { aside(structure.aside) }
            StructureChartView(
                layout: structure.layout, labels: structure.labels, color: WorkoutStyle.color(workout.header.type),
                line: structure.line, lineLabel: structure.lineLabel, showsCaption: false)
            if let flag = structure.flag {
                NoticeView(tone: .info, text: flag)
            }
        }
    }

    private func stepsSection(_ steps: FinishedCardio.Steps, sport: String?) -> some View {
        section("Steps") {
            PlanStepList(
                tree: steps.tree, distanceUnit: steps.distanceUnit, paceUnit: steps.paceUnit, sport: sport,
                color: WorkoutStyle.color(workout.header.type))
        }
    }

    // MARK: - Reps

    private func repsSection(_ reps: FinishedCardio.Reps) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            switch reps {
            case .message(let text):
                SectionHeading(title: "Reps") { aside("Garmin laps") }
                NoticeView(tone: .info, text: text)
            case .table(let table):
                SectionHeading(title: "Reps") { aside(table.aside) }
                repTable(table.reps)
                Text(table.footnote)
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted2)
            }
        }
    }

    private func aside(_ text: String) -> some View {
        Text(text)
            .font(.app(.caption, .bold))
            .foregroundStyle(Theme.muted2)
    }

    private func repTable(_ reps: [FinishedCardio.Rep]) -> some View {
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize {
                HStack(spacing: 8) {
                    Text("REP").frame(width: repWidth, alignment: .leading)
                    Spacer()
                    Text("PACE").frame(width: paceWidth, alignment: .leading)
                    Text("HR").frame(width: heartRateWidth, alignment: .leading)
                }
                .font(.app(.caption2, .heavy))
                .foregroundStyle(Theme.muted2)
                .accessibilityHidden(true)
            }
            ForEach(reps) { rep in
                if rep.id != reps.first?.id { RowDivider() }
                repRow(rep)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(rep))
            }
        }
    }

    private func spoken(_ rep: FinishedCardio.Rep) -> String {
        func value(_ text: String) -> String { text == SessionText.missing ? "no data" : text }
        let text = "Rep \(rep.number), pace \(value(rep.pace)), heart rate \(value(rep.heartRate))"
        return rep.isMiss ? "\(text), outside the target pace" : text
    }

    @ViewBuilder private func repRow(_ rep: FinishedCardio.Rep) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text("Rep \(rep.number) · \(rep.pace) · HR \(rep.heartRate)")
                    .font(.app(.subheadline, .heavy).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                if rep.isMiss {
                    Text("Outside the target pace")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.accentText)
                }
                bar(rep)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 8) {
                Text(String(rep.number))
                    .foregroundStyle(Theme.muted2)
                    .frame(width: repWidth, alignment: .leading)
                bar(rep)
                Text(rep.pace)
                    .foregroundStyle(rep.isMiss ? Theme.accentText : Theme.foreground)
                    .frame(width: paceWidth, alignment: .leading)
                Text(rep.heartRate)
                    .foregroundStyle(Theme.muted2)
                    .frame(width: heartRateWidth, alignment: .leading)
            }
            .font(.app(.subheadline, .heavy).monospacedDigit())
            .frame(minHeight: 34)
        }
    }

    private func bar(_ rep: FinishedCardio.Rep) -> some View {
        GeometryReader { proxy in
            Capsule()
                .fill(rep.isMiss ? Theme.accent : WorkoutStyle.color(workout.header.type))
                .frame(width: proxy.size.width * rep.bar)
        }
        .frame(height: 6)
    }

    // MARK: - Results

    private func resultsSection(_ results: FinishedCardio.Results?) -> some View {
        section("Results") {
            VStack(alignment: .leading, spacing: 8) {
                if let results {
                    Text("Entered manually")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                    if results.rows.isEmpty && results.notes == nil {
                        muted("Nothing entered.")
                    }
                    ForEach(results.rows) { field in
                        FinishedFieldRow(field: field)
                    }
                    if let notes = results.notes {
                        Text(notes)
                            .font(.app(.subheadline))
                            .foregroundStyle(Theme.foreground)
                    }
                } else {
                    muted("No results entered.")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    // MARK: - Plan, changes and coach

    private func planCard(_ plan: FinishedWorkout.PlanCard) -> some View {
        let route: AppRoute = plan.templateId.map(AppRoute.template) ?? .workout(plan.planId)
        return section("Plan vs actual") {
            VStack(alignment: .leading, spacing: 12) {
                muted(plan.text)
                NavigationLink(value: route) {
                    Text(plan.linkLabel)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier(AccessibilityID.finishedPlan)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private var changes: some View {
        section("Changes from the plan") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(workout.changes) { change in
                    VStack(alignment: .leading, spacing: 2) {
                        Text([change.label, change.target].compactMap { $0 }.joined(separator: " · "))
                            .font(.app(.subheadline, .medium))
                            .foregroundStyle(Theme.foreground)
                        if let reason = change.reason {
                            muted(reason)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var recommendations: some View {
        section("Coach recommendations") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(workout.recommendations) { note in
                    recommendation(note)
                }
            }
        }
    }

    // The severity is always said in words; the colour only repeats it.
    private func recommendation(_ note: FinishedWorkout.Note) -> some View {
        let color =
            switch note.severity.value {
            case .important?: Theme.danger
            case .caution?: Theme.warn
            default: Theme.info
            }
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { recommendationMeta(note, color: color) }
                VStack(alignment: .leading, spacing: 4) { recommendationMeta(note, color: color) }
            }
            Text(note.title)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            muted(note.body)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .leading) {
            Capsule()
                .fill(color)
                .frame(width: 4)
                .padding(.vertical, 8)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func recommendationMeta(_ note: FinishedWorkout.Note, color: Color) -> some View {
        ChipView(note.label, color: color)
        if let date = note.date {
            Text(date)
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
        }
    }
}

/// A label and its value on one line; stacked when they do not fit.
struct FinishedFieldRow: View {
    let field: FinishedWorkout.Field

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                label
                Spacer(minLength: 0)
                value
            }
            VStack(alignment: .leading, spacing: 2) {
                label
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(field.label): \(field.value == SessionText.missing ? "no data" : field.value)")
    }

    private var label: some View {
        Text(field.label)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
    }

    private var value: some View {
        Text(field.value)
            .font(.app(.subheadline, .medium).monospacedDigit())
            .foregroundStyle(Theme.foreground)
    }
}
