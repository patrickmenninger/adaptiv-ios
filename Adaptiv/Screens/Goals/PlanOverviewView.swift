import AdaptivKit
import SwiftUI

/// The coach's description of a plan: for the goal page and the review of a proposed plan.
struct PlanOverviewView: View {
    let overview: PlanOverview

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            section("Summary") { paragraph(overview.summary) }
            section("Typical week") { paragraph(overview.weeklyStructure) }
            section("How it builds") {
                ForEach(Array(overview.progression.enumerated()), id: \.offset) { stage in
                    card(stage.element)
                }
            }
            bullets("Principles", overview.principles)
            bullets("Assumptions", overview.assumptions)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.muted)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.foreground)
    }

    private func card(_ stage: PlanOverview.Stage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(PlanText.stageTitle(stage))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.foreground)
            paragraph(stage.objective)
            Text("Weekly volume: \(stage.weeklyVolume)")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            ForEach(Array(stage.keySessions.enumerated()), id: \.offset) { session in
                paragraph("• \(session.element)")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private func bullets(_ title: String, _ items: [String]) -> some View {
        if !items.isEmpty {
            section(title) {
                ForEach(Array(items.enumerated()), id: \.offset) { item in
                    paragraph("• \(item.element)")
                }
            }
        }
    }
}
