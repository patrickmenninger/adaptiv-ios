import AdaptivKit
import SwiftUI

/// Finished workouts, newest first, with a link to the Garmin activities.
struct HistoryScreen: View {
    @State private var model = PagedViewModel<HistoryViewData>(request: { .history(before: $0) })
    @State private var garmin = HistoryLinksModel()

    var body: some View {
        PagedListScreen(
            title: "History", model: model, texts: .history,
            rowCount: { $0.rows.count },
            nextCursor: { $0.nextCursor },
            footer: { PagedListTexts.historyFooter(timeZone: $0.timezone) },
            note: { garminFailed($0) ? "Garmin activity details could not be loaded." : nil },
            afterLoad: { page, userId, api in
                await garmin.load(sessionIDs: page.rows.map(\.id), userId: userId, api: api)
            }
        ) {
            activitiesLink
        } rows: { page in
            ForEach(page.rows) { row in
                HistoryRow(
                    id: row.id,
                    summary: HistoryRowSummary(
                        row, link: garmin.links?.value?.links[row.id], timeZone: page.timezone,
                        unit: page.distanceUnit))
            }
        }
    }

    private func garminFailed(_ page: HistoryViewData) -> Bool {
        guard garmin.sessionIDs == page.rows.map(\.id), let state = garmin.links?.state else { return false }
        return state.value == nil && state.error != nil
    }

    private var activitiesLink: some View {
        NavigationLink(value: AppRoute.activities) {
            HStack(spacing: 8) {
                Text("Garmin activities")
                    .font(.dm(16, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Icon.chevronRight.view(16).foregroundStyle(Theme.structureText)
            }
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.historyActivities)
    }
}

private struct HistoryRow: View {
    let id: UUID
    let summary: HistoryRowSummary

    var body: some View {
        NavigationLink(value: AppRoute.session(id)) {
            LibraryRow(title: summary.title, detail: detail) {
                WorkoutStyle.icon(summary.type).view(28).foregroundStyle(WorkoutStyle.color(summary.type))
            } trailing: {
                Icon.chevronRight.view(14).foregroundStyle(Theme.muted)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.historyRow(id.uuidString.lowercased()))
    }

    /// The type shows in the icon and a finished workout needs no word: only what is unusual is said.
    private var detail: String {
        let words = summary.chips
            .filter { $0.tone != .type && $0.tone != .success }
            // The line with Garmin's numbers already names it.
            .filter { summary.garmin == nil || $0.text != "Garmin" }
            .map(\.text)
        return [summary.when, summary.detail, summary.garmin, words.isEmpty ? nil : words.joined(separator: " · ")]
            .compactMap { $0 }.joined(separator: "\n")
    }
}
