import AdaptivKit
import SwiftUI

/// Planned hours per week of the coaching plan: one bar a week, grouped by phase. Spoken as one
/// sentence with every number.
struct PhasesChartView: View {
    let phases: HomeGoal.Phases

    private static let barArea: CGFloat = 92
    private static let groupSpacing: CGFloat = 8
    private static let weekSpacing: CGFloat = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading
            chart
                // The labels sit under narrow bars; the spoken sentence has everything.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HomeText.describePhases(phases))
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Plan phases")
                .font(.headline.weight(.heavy))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text("from your coaching plan · h / week")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.muted2)
        }
    }

    private var chart: some View {
        GeometryReader { proxy in
            let week = weekWidth(in: proxy.size.width)
            HStack(alignment: .top, spacing: Self.groupSpacing) {
                ForEach(phases.groups, id: \.key) { group in
                    column(group, weekWidth: week)
                }
            }
        }
        .frame(height: Self.barArea + 20)
    }

    private func weekWidth(in width: CGFloat) -> CGFloat {
        let weeks = phases.groups.reduce(0) { $0 + $1.weeks.count }
        let gaps =
            Self.groupSpacing * CGFloat(phases.groups.count - 1)
            + Self.weekSpacing * CGFloat(weeks - phases.groups.count)
        return max((width - gaps) / CGFloat(max(weeks, 1)), 1)
    }

    private func column(_ group: HomeGoal.Phases.Group, weekWidth: CGFloat) -> some View {
        let count = CGFloat(group.weeks.count)
        // One bar is narrower than a name like "Race week", so it gets the first word. As the last phase
        // that word may reach a little into the space on its left.
        let isSingleWeek = group.weeks.count == 1
        let label = isSingleWeek ? String(group.label.prefix { $0 != " " }) : group.label
        let isLastSingle = isSingleWeek && group.key == phases.groups.last?.key
        return VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: Self.weekSpacing) {
                ForEach(group.weeks, id: \.weekStart) { week in
                    bar(week)
                        .frame(width: weekWidth, height: Self.barArea, alignment: .bottom)
                }
            }
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Theme.muted2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: isLastSingle, vertical: false)
                .frame(
                    width: max(weekWidth * count + Self.weekSpacing * (count - 1), 1),
                    alignment: isLastSingle ? .trailing : .center)
        }
    }

    private func bar(_ week: HomeGoal.Phases.Week) -> some View {
        let isCurrent = week.state.value == .current
        let share = HomeText.barShare(week.hours, maxHours: phases.maxHours)
        return VStack(spacing: 2) {
            if isCurrent {
                Text("now")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Theme.foreground)
                    .fixedSize()
            }
            if let share {
                RoundedRectangle(cornerRadius: 2)
                    .fill(color(week))
                    // The current week leaves room for "now".
                    .frame(height: max(share, 0.04) * (Self.barArea - 16) * (isCurrent ? 0.82 : 1))
            }
        }
    }

    private func color(_ week: HomeGoal.Phases.Week) -> Color {
        switch week.state.value {
        case .current?: Theme.foreground
        case .past?: Theme.structureText
        default: Theme.structureText.opacity(0.35)
        }
    }
}
