import AdaptivKit
import SwiftUI

/// What was done.
struct FinishedWorkoutTab: View {
    let workout: FinishedWorkout
    @Binding var openUnit: String?
    /// Nil where no results can be entered.
    let results: FinishedResultsModel?
    @Binding var isResultsOpen: Bool
    let saveResults: () -> Void
    // Not private, or the memberwise initializer would be.
    @Environment(AppNavigator.self) var navigator
    /// Where a finger is on the planned and actual chart.
    @State var place: Int?

    private var color: Color { WorkoutStyle.color(workout.header.type) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let ended = workout.endedEarly {
                Text(ended).font(.dm(15)).foregroundStyle(Theme.muted).padding(.top, 14)
            }
            switch workout.content {
            case .strength(let strength):
                figures(strength.figures)
                records
                FinishedExerciseList(strength: strength, openUnit: $openUnit)
                Hairline()
            case .cardio(let cardio):
                figures(cardio.figures)
                records
                if let structure = cardio.structure { planned(structure) }
                if let reps = cardio.reps { efforts(reps, paceUnit: cardio.paceUnit) }
                if !cardio.items.isEmpty {
                    SectionTitle(title: "Steps").padding(.top, 20).padding(.bottom, 6)
                    StepLines(items: cardio.items, color: color)
                    Hairline()
                }
                entered(cardio.results)
            }
            changes
            coach
            if let plan = workout.plan {
                Button(plan.templateId == nil ? "See the plan" : "See the saved workout") {
                    navigator.open(plan.templateId.map(AppRoute.template) ?? .workout(plan.planId))
                }
                .font(.dm(15, .medium))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 48)
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.finishedPlan)
            }
        }
    }

    @ViewBuilder private func figures(_ values: [LabelledValue]) -> some View {
        if values.isEmpty {
            Text("Nothing was recorded").font(.dm(15)).foregroundStyle(Theme.muted).padding(.vertical, 18)
        } else {
            FigureRow(values: values).padding(.vertical, 18)
        }
    }

    // MARK: - Records

    @ViewBuilder private var records: some View {
        if let records = workout.records {
            VStack(alignment: .leading, spacing: 12) {
                Text(records.title).font(.dm(18, .bold)).accessibilityAddTraits(.isHeader)
                ForEach(records.lines) { line in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(line.title).font(.dm(16, .medium))
                            if let detail = line.meta ?? line.note {
                                Text(detail).font(.dm(14)).foregroundStyle(.white.opacity(0.78))
                            }
                        }
                        Spacer(minLength: 8)
                        Text(line.value).font(.dm(24, .light)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .foregroundStyle(.white)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { BluePanel() }
            .padding(.horizontal, -12)
            .padding(.bottom, 16)
        } else if workout.recordsUnreadable {
            NoticeView(tone: .warning, text: FinishedWorkout.recordsUnreadableText).padding(.bottom, 12)
        }
    }

    // MARK: - Cardio

    private func planned(_ structure: FinishedCardio.Structure) -> some View {
        let held = place.map { StructureChartView.reading($0, layout: structure.layout, line: structure.line) }
        let step = held?.step.flatMap { structure.readings.indices.contains($0) ? structure.readings[$0] : nil }
        return VStack(alignment: .leading, spacing: 8) {
            Hairline()
            HStack(spacing: 14) {
                Text(step ?? (structure.line.isEmpty ? "Planned" : "Planned and actual"))
                    .font(.dm(18, .bold))
                    .foregroundStyle(Theme.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let pace = held?.point?.pace {
                    let unit = structure.paceUnit
                    key("\(UnitFormat.paceToInput(pace, unit)) /\(unit.rawValue)", Theme.structureText, height: 3)
                        .fixedSize()
                } else if held == nil, !structure.line.isEmpty {
                    key("plan", color.opacity(0.35), height: 9)
                    key("pace", Theme.structureText, height: 3)
                }
            }
            .padding(.top, 8)
            StructureChartView(
                layout: structure.layout, labels: StructureChart.AxisLabels(start: nil, middle: nil, end: nil),
                color: color, line: structure.line, lineLabel: nil, showsCaption: false, place: $place)
            if let flag = structure.flag { Text(flag).font(.dm(14)).foregroundStyle(Theme.muted) }
        }
        .padding(.bottom, 14)
    }

    private func key(_ text: String, _ color: Color, height: CGFloat) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 11, height: height)
            Text(text).font(.dm(14)).foregroundStyle(Theme.muted)
        }
    }

    private func efforts(_ reps: FinishedCardio.Reps, paceUnit: PaceUnit) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Hairline()
            switch reps {
            case .message(let text):
                Text(text).font(.dm(14)).foregroundStyle(Theme.muted).padding(.vertical, 8)
            case .table(let table):
                SectionTitle(title: "Efforts", detail: "pace per \(paceUnit.rawValue)").padding(.top, 5)
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6, alignment: .topLeading), count: 4),
                    alignment: .leading, spacing: 12
                ) {
                    ForEach(table.reps) { rep in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(rep.pace).font(.dm(24, .light)).foregroundStyle(Theme.foreground)
                            if rep.heartRate != SessionText.missing {
                                Text("\(rep.heartRate) bpm").font(.dm(14, .medium)).foregroundStyle(Theme.foreground)
                            }
                            if let miss = rep.missText { Text(miss).font(.dm(14)).foregroundStyle(Theme.muted) }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(
                            "Effort \(rep.number), \(rep.pace)\(rep.target.map { ", planned \($0)" } ?? "")\(rep.missText.map { ", \($0)" } ?? "")")
                    }
                }
            }
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder private func entered(_ entered: FinishedCardio.Results?) -> some View {
        if let entered, !entered.rows.isEmpty || entered.notes != nil {
            SectionTitle(title: "Entered by you").padding(.top, 20)
            ForEach(entered.rows) { FinishedFieldRow(field: $0) }
            if let notes = entered.notes { Text(notes).font(.dm(15)).foregroundStyle(Theme.foreground) }
        }
        if let results {
            CardioResultsCard(
                model: results, isOpen: $isResultsOpen, title: results.saved == nil ? "Enter results" : "Change results",
                save: saveResults
            )
            .padding(.top, 12)
        }
    }

    // MARK: - Changes and coach

    @ViewBuilder private var changes: some View {
        if !workout.changes.isEmpty {
            SectionTitle(title: "Changed from the plan").padding(.top, 24).padding(.bottom, 2)
            ForEach(workout.changes) { change in
                VStack(alignment: .leading, spacing: 2) {
                    Text([change.target, change.label].compactMap { $0 }.joined(separator: ", "))
                        .font(.dm(16, .medium))
                        .foregroundStyle(Theme.foreground)
                    if let reason = change.reason { Text(reason).font(.dm(14)).foregroundStyle(Theme.muted) }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Hairline() }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private var coach: some View {
        if !workout.recommendations.isEmpty {
            SectionTitle(title: "From your coach").padding(.top, 24).padding(.bottom, 2)
            ForEach(workout.recommendations) { note in
                VStack(alignment: .leading, spacing: 3) {
                    Text(note.title).font(.dm(16, .semibold)).foregroundStyle(Theme.foreground)
                    Text(note.body).font(.dm(15)).foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Hairline() }
                .accessibilityElement(children: .combine)
            }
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
        .frame(minHeight: 46)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(field.label): \(field.value == SessionText.missing ? "no data" : field.value)")
    }

    private var label: some View { Text(field.label).font(.dm(16)).foregroundStyle(Theme.foreground) }

    private var value: some View {
        Text(field.value).font(.dm(16, .semibold)).monospacedDigit().foregroundStyle(Theme.foreground)
    }
}
