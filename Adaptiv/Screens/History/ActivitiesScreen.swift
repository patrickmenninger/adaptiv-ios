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
            EmptyView()
        } rows: { page in
            ForEach(page.rows) { row in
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
            LibraryRow(title: summary.title, detail: [summary.subtitle, summary.stats].compactMap { $0 }.joined(separator: "\n")) {
                WorkoutStyle.icon(summary.type).view(28).foregroundStyle(WorkoutStyle.color(summary.type))
            } trailing: {
                Icon.chevronRight.view(14).foregroundStyle(Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.activityRow(id.uuidString.lowercased()))
    }
}
