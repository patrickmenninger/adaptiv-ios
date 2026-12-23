import AdaptivKit
import Observation
import SwiftUI

/// An address the app was opened with, kept until the signed-in screens can follow it: at a cold launch
/// it arrives before they exist.
@MainActor
@Observable
final class OpenedLink {
    var sessionId: UUID?

    /// Anything that is not one of the app's addresses is ignored.
    func open(_ url: URL) {
        if case .session(let id)? = AppLink(url) { sessionId = id }
    }
}

extension AppNavigator {
    /// Shows a session's screen. One that is open already is not pushed again.
    func showSession(_ id: UUID) {
        let route = AppRoute.session(id)
        let paths: [(AppTab, [AppRoute])] = [
            (.home, homePath), (.calendar, calendarPath), (.goals, goalsPath), (.more, morePath),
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
        case .goals: goalsPath
        case .more: morePath
        }
    }

    private func removeLast(of tab: AppTab) {
        switch tab {
        case .home: homePath.removeLast()
        case .calendar: calendarPath.removeLast()
        case .goals: goalsPath.removeLast()
        case .more: morePath.removeLast()
        }
    }
}

/// Follows the Live Activity's address to the running workout; for any other session the app just opens.
struct OpensWorkoutLinks: ViewModifier {
    @Environment(OpenedLink.self) private var link: OpenedLink?
    @Environment(SessionModel.self) private var session
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession

    func body(content: Content) -> some View {
        content.onChange(of: link?.sessionId, initial: true) { follow() }
    }

    private func follow() {
        guard let id = link?.sessionId else { return }
        link?.sessionId = nil
        // The answer may be missing or from before the start: a running log of it on this phone is enough.
        let isRunning =
            activeSession.value?.session?.id == id
            || session.dependencies?.logs.holdsRunningStrengthLog(id) == true
        if isRunning { navigator.showSession(id) }
    }
}
