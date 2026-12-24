import AdaptivKit
import SwiftUI

/// The top of a goal's page: its name, what it is, the days to go, its dates and the milestones passed.
struct GoalHeroCard: View {
    let page: GoalPage
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(page.name)
                .font(.dm(28, .bold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(caption)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
                .padding(.top, 2)
            figures.padding(.top, 18)
            if page.milestonesTotal > 0 {
                progress.padding(.top, 16)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var caption: String {
        // A goal named after its type says it once.
        [page.typeLabel == page.name ? nil : page.typeLabel, page.roleLabel, page.statusLabel]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private var figures: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        return layout {
            if let days = page.days {
                Stat(value: days, label: page.daysUnit, size: 38)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let start = page.startDate {
                date("Start date", start)
            }
            date("Target date", page.targetDate)
        }
    }

    private func date(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.dm(17, .semibold)).foregroundStyle(Theme.foreground)
            Text(label).font(.dm(14)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var progress: some View {
        HStack(spacing: 12) {
            ProgressView(value: Double(page.milestonesPast), total: Double(page.milestonesTotal))
                .tint(Theme.structureText)
                .accessibilityLabel("Milestones passed")
            Text(page.passedText ?? "")
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
    }
}
