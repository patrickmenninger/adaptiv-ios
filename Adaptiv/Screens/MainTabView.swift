import AdaptivKit
import SwiftUI

/// The four tabs under the floating bar: Home, Calendar, Workouts, Settings.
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
    /// One draft and one save at a time for all Settings pages.
    @State private var settings = SettingsModel()
    @Environment(\.scenePhase) private var scenePhase
    /// The floating bar with the workout in progress above it.
    @State private var barHeight: CGFloat = 70
    /// The bar makes room for the keyboard, so that a search field stands right above it.
    @State private var isTyping = false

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
            .environment(settings)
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
            .task(id: loadKey) { await showLateRecords() }
            .task {
                Usage.count(.home)
                await sendUsage()
            }
            .watchesKeyboard($isTyping)
            #if DEBUG
            .task { UITestMode.start(navigator) }
            #endif
            .onReturnToForeground {
                Task {
                    await workout?.reconcile()
                    await loadActiveSession()
                }
                Task { await loadCoach() }
                Task { await showLateRecords() }
            }
    }

    private var tabs: some View {
        @Bindable var navigator = navigator
        return TabView(selection: $navigator.tab) {
            Tab(value: AppTab.home) {
                stack($navigator.homePath) { HomeScreen() }
            }
            Tab(value: AppTab.calendar) {
                stack($navigator.calendarPath) { CalendarScreen() }
            }
            Tab(value: AppTab.workouts) {
                stack($navigator.workoutsPath) { WorkoutsScreen() }
            }
            Tab(value: AppTab.settings) {
                stack($navigator.settingsPath) { SettingsMenuScreen() }
            }
        }
        .tint(Theme.structureText)
    }

    private func stack<Content: View>(
        _ path: Binding<[AppRoute]>, @ViewBuilder _ content: () -> Content
    ) -> some View {
        NavigationStack(path: path) {
            content()
                .roomForNavBar(isTyping ? 0 : barHeight)
                .navigationDestination(for: AppRoute.self) { route in
                    RouteDestination(route: route)
                        .roomForNavBar(route.hidesNavBar || isTyping || navigator.hidesBar ? 0 : barHeight)
                }
        }
        .toolbar(.hidden, for: .tabBar)
        .overlay(alignment: .bottom) {
            if path.wrappedValue.last?.hidesNavBar != true, !isTyping, !navigator.hidesBar {
                FloatingNavBar()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            }
        }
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

    /// Opens a finished workout whose big records came with Garmin's recording; its page shows them first.
    private func showLateRecords() async {
        guard loadKey != nil, let api = session.dependencies?.api, navigator.path.isEmpty else { return }
        for id in RecordWatch.shared.sessions {
            guard let view = try? await api.read(ViewRequest<SessionViewData>.session(id)),
                case .finished(let workout) = FinishedWorkoutPage(view), !workout.moments.isEmpty
            else { continue }
            // Something may have been opened while this was read.
            if navigator.path.isEmpty { navigator.open(.session(id)) }
            return
        }
    }

    private func loadCoach() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await coach.load(userId: userId, dependencies: dependencies, revision: changes.revision)
    }
}

extension View {
    /// Room at the bottom for what floats there. Inside the navigation stack, which passes no inset on.
    fileprivate func roomForNavBar(_ height: CGFloat) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: height).allowsHitTesting(false)
        }
    }
}
