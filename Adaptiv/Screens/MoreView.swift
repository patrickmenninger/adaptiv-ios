import AdaptivKit
import SwiftUI

/// The rows of the web app's More page.
private enum MoreDestination: String, Hashable {
    case goals, history, records, coach, coachMemory, workouts, exercises
    case widgets, integrations, export, usage, settings

    var route: AppRoute {
        switch self {
        case .goals: .goals
        case .history: .history
        case .records: .records
        case .coach: .coach
        case .coachMemory: .coachMemory
        case .workouts: .workouts
        case .exercises: .exercises
        case .widgets: .widgets
        case .integrations: .integrations
        case .export: .export
        case .usage: .usage
        case .settings: .settings
        }
    }

    var title: String {
        switch self {
        case .goals: "Goals"
        case .history: "History"
        case .records: "Records"
        case .coach: "Coach"
        case .coachMemory: "What your coach knows"
        case .workouts: "Workouts"
        case .exercises: "Exercises"
        case .widgets: "Widgets"
        case .integrations: "Integrations"
        case .export: "Export data"
        case .usage: "Usage"
        case .settings: "Settings"
        }
    }

    var meta: String {
        switch self {
        case .goals: "What you are training for"
        case .history: "Completed workouts and Garmin activities"
        case .records: "Your best lifts, times and power"
        case .coach: "Weekly reviews and plan changes"
        case .coachMemory: "Notes your coach keeps about you"
        case .workouts: "Your saved general workouts"
        case .exercises: "Your exercise library"
        case .widgets: "Your week on your iPhone Home Screen"
        case .integrations: "Garmin sync status"
        case .export: "CSV files of your data"
        case .usage: "What you use, and what you never do"
        case .settings: "Profile, units and coach access"
        }
    }

    var icon: Icon {
        switch self {
        case .goals: .target
        case .history: .history
        case .records: .setNumbers
        case .coach, .coachMemory: .setCoach
        case .workouts, .exercises: .sportLifting
        case .widgets: .week
        case .integrations: .setConnections
        case .export: .download
        case .usage: .setUnits
        case .settings: .setYou
        }
    }
}

private struct MoreGroup: Identifiable {
    let label: String
    let rows: [MoreDestination]

    var id: String { label }
}

struct MoreView: View {
    @Environment(SessionModel.self) private var session
    @Environment(CoachModel.self) private var coach
    @ScaledMetric private var tileSize: CGFloat = 28

    private let groups = [
        MoreGroup(label: "Training", rows: [.goals, .history, .records, .coach, .coachMemory, .workouts, .exercises]),
        MoreGroup(label: "Data and account", rows: [.widgets, .integrations, .export, .usage, .settings]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ProfileCard()
                Text("Everything else in adaptiv.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                ForEach(groups) { group in
                    section(group)
                }
                signOutButton
                Text(footer)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("More")
    }

    private func section(_ group: MoreGroup) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(group.label)
                .font(.app(.footnote, .medium))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(group.rows, id: \.self) { destination in
                    if destination != group.rows.first {
                        Rectangle()
                            .fill(Theme.line)
                            .frame(height: 1)
                    }
                    row(destination)
                }
            }
            .card()
        }
    }

    private func row(_ destination: MoreDestination) -> some View {
        NavigationLink(value: destination.route) {
            HStack(spacing: 14) {
                destination.icon.view()
                    .foregroundStyle(Theme.structureText)
                    .frame(width: tileSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination.title)
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.foreground)
                    Text(destination.meta)
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if destination == .coach, coach.pendingCount > 0 {
                    pendingCount(coach.pendingCount)
                }
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.moreRow(destination.rawValue))
    }

    private func pendingCount(_ count: Int) -> some View {
        Text("\(count)")
            .font(.app(.footnote, .semibold).monospacedDigit())
            .foregroundStyle(Theme.onWorkout)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Theme.accent, in: Capsule())
            .accessibilityLabel(CoachPending.text(count))
    }

    private var signOutButton: some View {
        Button {
            Task { await session.signOut() }
        } label: {
            HStack(spacing: 12) {
                if session.isSigningOut {
                    ProgressView()
                } else {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .accessibilityHidden(true)
                }
                Text(session.isSigningOut ? "Signing out…" : "Sign out")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.app(.subheadline))
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .card()
        .disabled(session.isSigningOut)
        .accessibilityIdentifier(AccessibilityID.signOut)
    }

    private var footer: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        guard let environment = session.environment else { return "Adaptiv \(version)" }
        return "Adaptiv \(version) · \(environment.rawValue)"
    }
}
