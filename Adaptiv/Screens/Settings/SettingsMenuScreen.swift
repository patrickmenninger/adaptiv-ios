import AdaptivKit
import SwiftUI

/// The first page of the Settings tab: names only, each row opens its own page.
struct SettingsMenuScreen: View {
    private struct MenuRow: Identifiable {
        let id: String
        let title: String
        var subtitle: String?
        let icon: Icon
        let route: AppRoute
    }

    private struct MenuGroup: Identifiable {
        let id: String
        var heading: String?
        let rows: [MenuRow]
    }

    @Environment(SessionModel.self) private var session
    @Environment(CoachModel.self) private var coach

    private let groups = [
        MenuGroup(id: "you", rows: [MenuRow(id: "you", title: "You", icon: .setYou, route: .settingsPage(.you))]),
        MenuGroup(
            id: "training",
            rows: [
                MenuRow(id: "units", title: "Units", icon: .setUnits, route: .settingsPage(.units)),
                MenuRow(id: "numbers", title: "Training numbers", icon: .setNumbers, route: .settingsPage(.numbers)),
            ]),
        MenuGroup(
            id: "services",
            rows: [
                MenuRow(id: "coachSettings", title: "Coach", icon: .setCoach, route: .settingsPage(.coach)),
                MenuRow(
                    id: "notifications", title: "Notifications", icon: .setNotifications,
                    route: .settingsPage(.notifications)),
                MenuRow(id: "integrations", title: "Connections", icon: .setConnections, route: .integrations),
            ]),
        MenuGroup(
            id: "app",
            rows: [
                MenuRow(id: "appearance", title: "Appearance", icon: .setAppearance, route: .settingsPage(.appearance)),
                MenuRow(id: "export", title: ExportText.title, icon: .download, route: .export),
            ]),
        // The mockup has no way to these yet.
        MenuGroup(
            id: "more", heading: "More",
            rows: [
                MenuRow(id: "history", title: "History", icon: .history, route: .history),
                MenuRow(
                    id: "coach", title: "Coach", subtitle: "Reviews and proposed changes", icon: .setCoach,
                    route: .coach),
                MenuRow(id: "goals", title: "Goals", icon: .target, route: .goals),
                MenuRow(id: "exercises", title: "Exercises", icon: .sportLifting, route: .exercises),
                MenuRow(id: "widgets", title: "Widgets", icon: .week, route: .widgets),
                MenuRow(id: "usage", title: "Usage", icon: .sportOther, route: .usage),
            ]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Settings")
                    .font(.dm(32, .bold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, -4)
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        if let heading = group.heading {
                            Text(heading)
                                .font(.dm(14))
                                .foregroundStyle(Theme.muted)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(group.rows) { row($0) }
                    }
                }
                Text(footer)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 16)
        }
        .screenBackground()
        .ownTop()
    }

    private func row(_ row: MenuRow) -> some View {
        NavigationLink(value: row.route) {
            HStack(spacing: 16) {
                row.icon.view(26)
                    .foregroundStyle(Theme.structureText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.dm(18, .semibold))
                        .foregroundStyle(Theme.foreground)
                    if let subtitle = row.subtitle {
                        Text(subtitle).font(.dm(14)).foregroundStyle(Theme.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if row.id == "coach", coach.pendingCount > 0 {
                    pendingCount(coach.pendingCount)
                }
                Icon.chevronRight.view(14)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 58)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.moreRow(row.id))
    }

    private func pendingCount(_ count: Int) -> some View {
        Text("\(count)")
            .font(.dm(14, .semibold).monospacedDigit())
            .foregroundStyle(Theme.onPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Theme.primary, in: Capsule())
            .accessibilityLabel(CoachPending.text(count))
    }

    private var footer: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        guard let environment = session.environment else { return "Adaptiv \(version)" }
        return "Adaptiv \(version) · \(environment.rawValue)"
    }
}
