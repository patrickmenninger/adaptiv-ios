import AdaptivKit
import SwiftUI

/// The web app's tab bar: Home, Calendar, Goals, More.
struct MainTabView: View {
    @Environment(SessionModel.self) private var session
    // Held here, so that signing out drops all of it.
    @State private var navigator = AppNavigator()
    @State private var changes = DataChanges()
    @State private var activeSession = RemoteViewModel<ActiveSessionViewData>()
    @State private var coach = CoachModel()
    @State private var garmin = GarminModel()

    var body: some View {
        tabs
            .environment(navigator)
            .environment(changes)
            .environment(activeSession)
            .environment(coach)
            .environment(garmin)
            .refreshesWidget(changes: changes, coach: coach)
            .task(id: loadKey) { await loadActiveSession() }
            // On its own, so that Home does not wait for it.
            .task(id: loadKey) { await loadCoach() }
            .onReturnToForeground {
                Task { await loadActiveSession() }
                Task { await loadCoach() }
            }
    }

    private var tabs: some View {
        @Bindable var navigator = navigator
        return TabView(selection: $navigator.tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                stack($navigator.homePath) {
                    HomeScreen()
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabHome)

            Tab("Calendar", systemImage: "calendar", value: AppTab.calendar) {
                stack($navigator.calendarPath) {
                    CalendarScreen()
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabCalendar)

            Tab("Goals", systemImage: "target", value: AppTab.goals) {
                stack($navigator.goalsPath) {
                    GoalsScreen()
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabGoals)

            Tab("More", systemImage: "ellipsis", value: AppTab.more) {
                stack($navigator.morePath) {
                    MoreView()
                }
            }
            // The changes waiting for a decision; none shows no badge.
            .badge(coach.pendingCount)
            .accessibilityIdentifier(AccessibilityID.tabMore)
        }
        // The active tab uses the text colour; tappable text inside each tab uses `structure-text`.
        .tint(Theme.foreground)
    }

    private func stack<Content: View>(
        _ path: Binding<[AppRoute]>, @ViewBuilder _ content: () -> Content
    ) -> some View {
        NavigationStack(path: path) {
            content()
                .activeWorkoutBar()
                .navigationDestination(for: AppRoute.self) { route in
                    RouteDestination(route: route)
                }
        }
        .tint(Theme.structureText)
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func loadActiveSession() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await activeSession.load(userId: userId, api: dependencies.api)
    }

    private func loadCoach() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await coach.load(userId: userId, dependencies: dependencies, revision: changes.revision)
    }
}
