import AdaptivKit
import SwiftUI

/// The large goal card, in the colours of Home's: type, role, name, dates, days and milestones.
struct GoalHeroCard: View {
    let page: GoalPage
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(caption.uppercased())
                    .font(.caption2.weight(.heavy))
                    .tracking(1)
                    .opacity(0.85)
                Text(page.name)
                    .font(.title.weight(.heavy))
                    .accessibilityAddTraits(.isHeader)
            }
            dates
            if page.milestonesTotal > 0 {
                progress
            }
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.structure, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var caption: String {
        [page.typeLabel, page.roleLabel, page.statusLabel].compactMap { $0 }.joined(separator: " · ")
    }

    private var dates: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 16))
        return layout {
            if let start = page.startDate {
                date("Start date", start)
            }
            date("Target date", page.targetDate)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let days = page.days {
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                    Text(days)
                        .font(.largeTitle.weight(.heavy).monospacedDigit())
                    Text(page.daysUnit)
                        .font(.caption.weight(.bold))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func date(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .opacity(0.85)
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
    }

    private var progress: some View {
        HStack(spacing: 12) {
            ProgressView(value: Double(page.milestonesPast), total: Double(page.milestonesTotal))
                .tint(.white)
                .accessibilityLabel("Milestones passed")
            Text(page.passedText ?? "")
                .font(.caption.weight(.bold))
        }
    }
}
