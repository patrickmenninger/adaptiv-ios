import AdaptivKit
import SwiftUI

/// The rounded bar of the four tabs that floats over the page, with the workout in progress above it.
struct FloatingNavBar: View {
    @Environment(AppNavigator.self) private var navigator
    @Environment(CoachModel.self) private var coach
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var active

    static let height: CGFloat = 62

    var body: some View {
        VStack(spacing: 8) {
            if let session = active.value?.session, navigator.path.last != .session(session.id) {
                MinimisedWorkout(session: session)
            }
            HStack {
                tab(.home, .navHome, "Home", AccessibilityID.tabHome)
                Spacer()
                tab(.calendar, .navCalendar, "Calendar", AccessibilityID.tabCalendar)
                Spacer()
                tab(.workouts, .navWorkouts, "Workouts", AccessibilityID.tabWorkouts)
                Spacer()
                tab(.settings, .more, "Settings", AccessibilityID.tabSettings)
            }
            .padding(.horizontal, 20)
            .frame(height: Self.height)
            .background(Theme.nav, in: Capsule())
            .shadow(color: Color(red: 8 / 255, green: 18 / 255, blue: 36 / 255).opacity(0.28), radius: 13, y: 10)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        // The search bar of the Workouts tab stands right above and brings its own.
        .background(alignment: .bottom) {
            if navigator.tab != .workouts || !navigator.workoutsPath.isEmpty { BottomFade() }
        }
        // A bar stays a bar at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    private func tab(_ tab: AppTab, _ icon: Icon, _ name: String, _ identifier: String) -> some View {
        let isSelected = navigator.tab == tab
        let badge = tab == .settings ? coach.pendingCount : 0
        return Button {
            navigator.select(tab)
        } label: {
            icon.view(25)
                .foregroundStyle(isSelected ? Theme.navActive : .white)
                .frame(width: 48, height: 48)
                .overlay(alignment: .topTrailing) {
                    if badge > 0 {
                        Circle().fill(Theme.skyLow).frame(width: 8, height: 8).padding(9)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(name), \(CoachPending.text(badge))" : name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// Lets the page fade out under what floats at the bottom.
struct BottomFade: View {
    var body: some View {
        LinearGradient(
            stops: [.init(color: Theme.bg.opacity(0), location: 0), .init(color: Theme.bg, location: 0.45)],
            startPoint: .top, endPoint: .bottom
        )
        .padding(.top, -24)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// The workout in progress as a bar. A tap opens it again.
private struct MinimisedWorkout: View {
    let session: ActiveSessionViewData.Session
    @Environment(AppNavigator.self) private var navigator
    @Environment(SessionModel.self) private var model
    /// Only of a workout logged on this phone.
    @State private var log: SessionLog?

    init(session: ActiveSessionViewData.Session) {
        self.session = session
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let time = log.map { SessionClock.clock($0.elapsedSeconds(now: context.date)) }
                ?? session.dockTime(now: context.date)
            let now = log?.nowLine(at: context.date)
            Button {
                navigator.open(.session(session.id))
            } label: {
                HStack(spacing: 12) {
                    WorkoutStyle.icon(session.workoutType).view(26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(session.displayTitle).font(.dm(16, .bold))
                        if let now { Text(now).font(.dm(13)).monospacedDigit().opacity(0.85) }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(time).font(.dm(20)).monospacedDigit()
                    Icon.chevronUp.view(18)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 20)
                .frame(minHeight: 58)
                .background { BluePanel(cornerRadius: 29) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                ["Workout in progress: \(session.displayTitle)", time, now].compactMap { $0 }.joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(AccessibilityID.activeWorkoutBar)
        }
        .task(id: session.id) { await follow() }
    }

    private func follow() async {
        guard let logs = model.dependencies?.logs, logs.holdsStrengthLog(session.id) || logs.holdsCardioLog(session.id)
        else {
            log = nil
            return
        }
        let changes = logs.changes(of: session.id)
        read(logs)
        for await _ in changes { read(logs) }
    }

    private func read(_ logs: SessionLogStore) {
        // What is wrong with a log is said on the workout's own page.
        if case .log(let current)? = try? logs.read(session.id) { log = current } else { log = nil }
    }
}
