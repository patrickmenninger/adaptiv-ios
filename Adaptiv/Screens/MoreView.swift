import AdaptivKit
import SwiftUI

/// The rows of the web app's More page.
private enum MoreDestination: String, Hashable {
    case history, records, coach, coachMemory, workouts, exercises
    case widgets, integrations, export, usage, settings

    var route: AppRoute {
        switch self {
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

    var symbol: String {
        switch self {
        case .history: "clock.arrow.circlepath"
        case .records: "flag"
        case .coach, .coachMemory: "bolt"
        case .workouts, .exercises: "dumbbell"
        case .widgets: "photo"
        case .integrations: "link"
        case .export: "square.and.arrow.down"
        case .usage: "chart.bar"
        case .settings: "gearshape"
        }
    }

    var color: Color {
        switch self {
        case .history: Theme.cSwim
        case .records: Theme.accent
        case .coach, .integrations: Theme.structureText
        case .widgets: Theme.info
        case .coachMemory, .export: Theme.warn
        case .workouts: Theme.mHrv
        case .exercises: Theme.cLift
        case .settings, .usage: Theme.muted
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
    @ScaledMetric private var tileSize: CGFloat = 40

    private let groups = [
        MoreGroup(label: "Training", rows: [.history, .records, .coach, .coachMemory, .workouts, .exercises]),
        MoreGroup(label: "Data and account", rows: [.widgets, .integrations, .export, .usage, .settings]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ProfileCard()
                Text("Everything else in adaptiv.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                ForEach(groups) { group in
                    section(group)
                }
                signOutButton
                Text(footer)
                    .font(.footnote)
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
                .font(.footnote.weight(.medium))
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
                Image(systemName: destination.symbol)
                    .foregroundStyle(destination.color)
                    .frame(width: tileSize, height: tileSize)
                    .background(destination.color.opacity(0.16), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.foreground)
                    Text(destination.meta)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if destination == .coach, coach.pendingCount > 0 {
                    pendingCount(coach.pendingCount)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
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
            .font(.footnote.weight(.semibold).monospacedDigit())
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
            .font(.subheadline)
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
