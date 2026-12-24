import AdaptivKit
import SwiftUI

/// The primary goal: a plain coloured card (no photo), the plan's phases and the milestones.
struct GoalSection: View {
    let goal: GoalSummary?
    let otherGoals: Int
    @Environment(AppNavigator.self) var navigator
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeading(title: "Goals") {
                Button {
                    navigator.open(.goals)
                } label: {
                    Text(otherGoals > 0 ? "\(otherGoals) more" : "All goals")
                        .font(.app(.footnote, .bold))
                        .foregroundStyle(Theme.structureText)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let goal {
                hero(goal)
                if let phases = goal.phases {
                    PhasesChartView(phases: phases)
                }
                milestones(goal)
            } else {
                empty
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 4) {
            Text("No active goals")
                .fontWeight(.bold)
                .foregroundStyle(Theme.foreground)
            Button("Create a goal") { navigator.open(.newGoal) }
                .font(.app(.subheadline))
                .underline()
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .card()
    }

    private func hero(_ goal: GoalSummary) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
        return NavigationLink(value: AppRoute.goal(goal.id)) {
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text(goal.caption.uppercased())
                        .font(.app(.caption2, .heavy))
                        .tracking(1)
                        .opacity(0.85)
                    Text(goal.name)
                        .font(.app(.title2, .heavy))
                    if let subtitle = goal.subtitle {
                        Text(subtitle)
                            .font(.app(.footnote, .semibold))
                            .opacity(0.9)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let days = goal.days {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(days)
                            .font(.app(.largeTitle, .heavy).monospacedDigit())
                        Text(goal.daysUnit)
                            .font(.app(.caption, .bold))
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .bottomLeading)
            .background(Theme.structure, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func milestones(_ goal: GoalSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Milestones")
                    .font(.app(.headline, .heavy))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !goal.milestones.isEmpty {
                    Text(goal.passedText)
                        .font(.app(.caption, .bold))
                        .foregroundStyle(Theme.muted2)
                }
            }
            if goal.milestones.isEmpty {
                Text("No milestones yet.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                Button("Add one") { navigator.open(.goal(goal.id)) }
                    .font(.app(.subheadline))
                    .underline()
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
            } else {
                ForEach(goal.milestones) { milestone in
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                    self.milestone(milestone)
                }
            }
        }
    }

    private func milestone(_ milestone: GoalSummary.Milestone) -> some View {
        HStack(spacing: 12) {
            marker(milestone)
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.name)
                    .font(.app(.subheadline, .bold))
                    .foregroundStyle(Theme.foreground)
                Text(milestone.detail)
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(milestone.remaining)
                .font(.app(.caption, milestone.isNext ? .heavy : .bold))
                .foregroundStyle(milestone.isNext ? Theme.structureText : Theme.muted)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    /// Filled when passed, a ring when still to come; the text on the right says the same.
    private func marker(_ milestone: GoalSummary.Milestone) -> some View {
        Circle()
            .strokeBorder(Theme.structureText, lineWidth: 1.5)
            .background(Circle().fill(milestone.isPassed ? Theme.structureText : .clear))
            .frame(width: 10, height: 10)
            .opacity(milestone.isPassed || milestone.isNext ? 1 : 0.6)
            .accessibilityHidden(true)
    }
}
