import AdaptivKit
import SwiftUI

/// "This week": done against planned, per sport.
struct WeekSection: View {
    let summary: WeekSummary
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "This week") {
                if let range = summary.range {
                    Text("\(range) · done / planned")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.muted2)
                }
            }
            // Not a lazy grid: its rows would be missing for VoiceOver until they are scrolled near.
            Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: summary.rows.count, by: columnCount)), id: \.self) { start in
                    GridRow {
                        ForEach(summary.rows[start..<min(start + columnCount, summary.rows.count)]) { row in
                            volume(row)
                        }
                    }
                }
            }
        }
    }

    private var columnCount: Int { typeSize.isAccessibilitySize ? 1 : 2 }

    private func volume(_ row: WeekSummary.Row) -> some View {
        NavigationLink(value: AppRoute.history) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(color(row.id))
                        .frame(width: 8, height: 8)
                    Text(row.label)
                }
                Text("\(row.value) \(Text(row.detail).foregroundStyle(Theme.muted))")
                    .monospacedDigit()
                ProgressBar(fraction: row.ratio, color: color(row.id))
            }
            .font(.footnote.weight(.bold))
            .foregroundStyle(Theme.foreground)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityAddTraits(.isButton)
    }

    private func color(_ id: String) -> Color {
        WorkoutStyle.color(id)
    }
}
