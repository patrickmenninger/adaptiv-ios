import AdaptivKit
import SwiftUI

/// What the watch recorded.
struct FinishedGarminTab: View {
    let garmin: FinishedWorkout.Garmin?
    // Not private, or the memberwise initializer would be.
    @Environment(AppNavigator.self) var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let garmin {
                if garmin.isSuggested {
                    NoticeView(tone: .info, text: "Garmin's recording looks like this workout. Confirm it on its page.")
                        .padding(.top, 14)
                }
                GarminDetailsView(content: garmin.content) { EmptyView() }
                link("Open the Garmin activity", AccessibilityID.finishedActivity) {
                    navigator.open(.activity(garmin.activityId))
                }
            } else {
                EmptyPart(title: "Nothing from Garmin yet") {
                    Text("Once your watch has synced, its recording of this workout shows here.")
                        .font(.dm(15))
                        .foregroundStyle(Theme.muted)
                    link("Garmin activities", AccessibilityID.finishedActivities) { navigator.open(.activities) }
                }
            }
        }
    }

    private func link(_ text: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.dm(15, .semibold))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 48)
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
    }
}

/// This workout against the last times.
struct FinishedInsightsTab: View {
    let content: FinishedWorkout.Content
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            switch content {
            case .strength(let strength): lifting(strength)
            case .cardio(let cardio): self.cardio(cardio.graphs)
            }
        }
        .padding(.top, 20)
    }

    @ViewBuilder private func lifting(_ strength: FinishedStrength) -> some View {
        if let volume = strength.insights.volume { ColumnGraphView(graph: volume, color: color) }
        if !strength.insights.byExercise.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "By exercise")
                AmountBars(bars: strength.insights.byExercise, color: color)
                if let note = strength.insights.bodyWeightNote {
                    Text(note).font(.dm(14)).foregroundStyle(Theme.muted)
                }
            }
        }
        MusclesSection(summary: strength.muscles, title: "Muscles worked", linksToExercises: true)
        if let empty = strength.volumeEmptyText, strength.insights.volume == nil {
            Text(empty).font(.dm(15)).foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder private func cardio(_ graphs: CardioInsights) -> some View {
        if let onTarget = graphs.onTarget {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "On target")
                HStack(alignment: .firstTextBaseline) {
                    (Text("\(onTarget.done)").font(.dm(38, .light)).foregroundStyle(Theme.foreground)
                        + Text(" of \(onTarget.of)").font(.dm(16)).foregroundStyle(Theme.muted))
                    Spacer(minLength: 8)
                    if let target = graphs.target { Text(target).font(.dm(14)).foregroundStyle(Theme.muted) }
                }
                HStack(spacing: 4) {
                    ForEach(0..<onTarget.of, id: \.self) { place in
                        Capsule().fill(place < onTarget.done ? color : color.opacity(0.26)).frame(height: 8)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        if let efforts = graphs.efforts { ColumnGraphView(graph: efforts, color: color) }
        if !graphs.best.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(title: "Best efforts in this workout").padding(.bottom, 4)
                ForEach(graphs.best) { best in
                    HStack {
                        Text(best.name).font(.dm(16)).frame(maxWidth: .infinity, alignment: .leading)
                        Text(best.value).font(.dm(16, .bold)).monospacedDigit()
                        Text(best.isNew ? "New best" : best.best)
                            .font(.dm(14, best.isNew ? .bold : .regular))
                            .foregroundStyle(best.isNew ? Theme.structureText : Theme.muted)
                            .frame(minWidth: 96, alignment: .trailing)
                    }
                    .foregroundStyle(Theme.foreground)
                    .frame(minHeight: 46)
                    .overlay(alignment: .bottom) { Hairline() }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        if let distance = graphs.distance { ColumnGraphView(graph: distance, color: color) }
        if graphs.onTarget == nil, graphs.efforts == nil, graphs.best.isEmpty, graphs.distance == nil {
            EmptyPart(title: "Nothing to compare yet") {
                Text("Once Garmin's recording is here, this shows how it went against the last times.")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}
