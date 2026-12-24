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
            Text("Every finished workout, newest first.")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            activitiesLink
        } rows: { page in
            ForEach(page.rows) { row in
                if row.id != page.rows.first?.id { RowDivider() }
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
            HStack(spacing: 12) {
                Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                    .foregroundStyle(Theme.structureText)
                    .accessibilityHidden(true)
                Text("Garmin activities")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
        .accessibilityIdentifier(AccessibilityID.historyActivities)
    }
}

private struct HistoryRow: View {
    let id: UUID
    let summary: HistoryRowSummary

    var body: some View {
        NavigationLink(value: AppRoute.session(id)) {
            ListRow(icon: WorkoutStyle.icon(summary.type), color: color, title: summary.title) {
                if let when = summary.when { Text(when) }
                Text(summary.detail)
                if let garmin = summary.garmin { Text(garmin) }
                chips
                    .padding(.top, 4)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.historyRow(id.uuidString.lowercased()))
    }

    private var color: Color { WorkoutStyle.color(summary.type) }

    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipList }
            VStack(alignment: .leading, spacing: 6) { chipList }
        }
    }

    private var chipList: some View {
        ForEach(summary.chips, id: \.self) { chip in
            switch chip.tone {
            case .type: ChipView(chip.text, color: color)
            case .neutral: ChipView(chip.text, foreground: Theme.muted, background: Theme.cell)
            case .success: ChipView(chip.text, color: Theme.structureText)
            case .warning: ChipView(chip.text, color: Theme.warn)
            }
        }
    }
}
