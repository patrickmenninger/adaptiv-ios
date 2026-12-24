import AdaptivKit
import SwiftUI

/// Imported Garmin activities, newest first.
struct ActivitiesScreen: View {
    @State private var model = PagedViewModel<ActivitiesViewData>(request: { .activities(before: $0) })

    var body: some View {
        PagedListScreen(
            title: "Garmin activities", model: model, texts: .activities,
            rowCount: { $0.rows.count },
            nextCursor: { $0.nextCursor },
            footer: { PagedListTexts.activitiesFooter(timeZone: $0.timezone) },
            note: { _ in nil },
            afterLoad: { _, _, _ in }
        ) {
            Text("Completed activities imported from Garmin.")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        } rows: { page in
            ForEach(page.rows) { row in
                if row.id != page.rows.first?.id { RowDivider() }
                ActivityRow(
                    id: row.id,
                    summary: ActivityRowSummary(row, timeZone: page.timezone, unit: page.distanceUnit))
            }
        }
    }
}

private struct ActivityRow: View {
    let id: UUID
    let summary: ActivityRowSummary

    var body: some View {
        NavigationLink(value: AppRoute.activity(id)) {
            ListRow(
                icon: WorkoutStyle.icon(summary.type), color: WorkoutStyle.color(summary.type),
                title: summary.title
            ) {
                Text(summary.subtitle)
                if let stats = summary.stats { Text(stats) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.activityRow(id.uuidString.lowercased()))
    }
}
