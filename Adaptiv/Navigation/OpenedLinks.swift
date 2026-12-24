import AdaptivKit
import Observation
import SwiftUI

/// An address the app was opened with, kept until the signed-in screens can follow it: at a cold launch
/// it arrives before they exist.
@MainActor
@Observable
final class OpenedLink {
    /// The app's one, which the notification centre's delegate reaches too.
    static let shared = OpenedLink()

    var sessionId: UUID?
    /// The weigh-in reminder was tapped.
    var opensWeight = false

    /// Anything that is not one of the app's addresses is ignored.
    func open(_ url: URL) {
        if case .session(let id)? = AppLink(url) {
            sessionId = id
            Usage.count(.liveOpen)
        }
    }
}

extension AppNavigator {
    /// Shows a session's screen.
    func showSession(_ id: UUID) {
        show(.session(id))
    }

    /// Shows a screen from outside the app. One that is open already is not pushed again.
    func show(_ route: AppRoute) {
        let paths: [(AppTab, [AppRoute])] = [
            (.home, homePath), (.calendar, calendarPath), (.workouts, workoutsPath), (.settings, settingsPath),
        ]
        // The current tab first.
        let found =
            paths.first { $0.0 == tab && $0.1.contains(route) } ?? paths.first { $0.1.contains(route) }
        guard let found else {
            open(route)
            return
        }
        tab = found.0
        // Back to it, from whatever was opened on it.
        while path(of: tab).last != route { removeLast(of: tab) }
    }

    private func path(of tab: AppTab) -> [AppRoute] {
        switch tab {
        case .home: homePath
        case .calendar: calendarPath
        case .workouts: workoutsPath
        case .settings: settingsPath
        }
    }

    private func removeLast(of tab: AppTab) {
        switch tab {
        case .home: homePath.removeLast()
        case .calendar: calendarPath.removeLast()
        case .workouts: workoutsPath.removeLast()
        case .settings: settingsPath.removeLast()
        }
    }
}

/// Follows the Live Activity's address to the running workout; for any other session the app just opens.
/// A tap on the weigh-in reminder leads to the Weight page.
struct OpensWorkoutLinks: ViewModifier {
    @Environment(OpenedLink.self) private var link: OpenedLink?
    @Environment(SessionModel.self) private var session
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession

    func body(content: Content) -> some View {
        content
            .onChange(of: link?.sessionId, initial: true) { follow() }
            .onChange(of: link?.opensWeight, initial: true) { followWeighIn() }
    }

    private func followWeighIn() {
        guard link?.opensWeight == true else { return }
        link?.opensWeight = false
        navigator.show(.weight)
        Usage.count(.weighinOpen)
    }

    private func follow() {
        guard let id = link?.sessionId else { return }
        link?.sessionId = nil
        // The answer may be missing or from before the start: a running log of it on this phone is enough.
        let isRunning =
            activeSession.value?.session?.id == id
            || session.dependencies?.logs.holdsRunningLog(id) == true
        if isRunning { navigator.showSession(id) }
    }
}
