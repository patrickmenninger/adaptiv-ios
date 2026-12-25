import AdaptivKit
import SwiftUI

/// The body diagram (decorative) and the list of sets per muscle that says the same.
struct MusclesSection: View {
    let summary: MuscleSummary
    var title = "Muscles targeted"
    /// The exercises without muscle data lead to the library, where they are set.
    var linksToExercises = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: title, detail: "sets")
            if summary.isEmpty {
                Text("No sets yet, so no muscles to show.")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 16) {
                    figure(BodyFigure.front, "Front")
                    figure(BodyFigure.back, "Back")
                }
                if !summary.rows.isEmpty {
                    list
                }
                if !summary.unknown.isEmpty {
                    unknown
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func figure(_ regions: [BodyFigure.Region], _ label: String) -> some View {
        VStack(spacing: 4) {
            BodyFigureView(regions: regions, base: Theme.soft2, line: Theme.bg) { muscle in
                let shade = summary.shade(muscle)
                return shade > 0 ? Theme.cLift.opacity(shade) : Theme.cell
            }
            .frame(maxWidth: 150)
            Text(label).font(.dm(12)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var unknown: some View {
        let text = "Muscles not set for: \(summary.unknown.joined(separator: ", "))"
        if linksToExercises {
            NavigationLink(value: AppRoute.exercises) {
                Text("\(text) — \(Text("edit in Exercises").underline())")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text(text)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
        }
    }

    private var list: some View {
        let most = summary.rows.map(\.weighted).max() ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            AmountBars(
                bars: summary.rows.map { row in
                    AmountBar(
                        id: row.muscle.rawValue, name: MuscleSummary.label(row.muscle),
                        value: LoggerText.number(row.weighted), part: most > 0 ? row.weighted / most : 0)
                }, color: Theme.cLift)
            Text("Main muscles count a full set, helpers half a set.").font(.dm(14)).foregroundStyle(Theme.muted)
        }
        .padding(.top, 8)
    }
}
