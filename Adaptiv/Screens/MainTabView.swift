import AdaptivKit
import SwiftUI

/// The web app's tab bar: Home, Calendar, Goals, More.
struct MainTabView: View {
    @Environment(SessionModel.self) private var session
    @Environment(WorkoutCoordinator.self) private var workout: WorkoutCoordinator?
    // Held here, so that signing out drops all of it.
    @State private var navigator = AppNavigator()
    @State private var changes = DataChanges()
    @State private var activeSession = RemoteViewModel<ActiveSessionViewData>()
    @State private var finishedEdits = FinishedEdits()
    @State private var coach = CoachModel()
    @State private var garmin = GarminModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        tabs
            // Inside the environment below, which it reads.
            .modifier(OpensWorkoutLinks())
            .environment(navigator)
            .environment(changes)
            .environment(activeSession)
            .environment(finishedEdits)
            .environment(coach)
            .environment(garmin)
            .refreshesWidget(changes: changes, coach: coach)
            // Before the app is suspended, which it may not come back from.
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { finishedEdits.flush() }
                if phase == .background { Task { await sendUsage() } }
            }
            .task(id: loadKey) { await loadActiveSession() }
            // On its own, so that Home does not wait for it.
            .task(id: loadKey) { await loadCoach() }
            .task { await workout?.reconcile() }
            .task {
                Usage.count(.home)
                await sendUsage()
            }
            #if DEBUG
            .task { UITestMode.start(navigator) }
            #endif
            .onReturnToForeground {
                Task {
                    await workout?.reconcile()
                    await loadActiveSession()
                }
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
        let revision = changes.revision
        // Only an answer of the server says what is running; a failed load says nothing. Nor does one asked
        // for before a write, such as the start of the workout: it would end the new activity.
        if let answer = await activeSession.load(userId: userId, api: dependencies.api),
            revision == changes.revision
        {
            await workout?.serverRunning(answer.session?.id)
        }
    }

    private func sendUsage() async {
        guard let api = session.dependencies?.api else { return }
        await Usage.send(api)
    }

    private func loadCoach() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await coach.load(userId: userId, dependencies: dependencies, revision: changes.revision)
    }
}
