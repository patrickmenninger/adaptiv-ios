import AdaptivKit
import Foundation
import Observation

/// Every screen that can be opened on top of a tab.
enum AppRoute: Hashable {
    case workout(UUID)
    case session(UUID)
    case activity(UUID)
    case exercise(UUID)
    case goal(UUID)
    case goals
    case recovery
    case calendar
    case activities
    /// With the day it is meant for, if one was chosen.
    case newWorkout(CalendarDate?)
    case history, records, coach, coachMemory, workouts, exercises
    case integrations, export, settings
}

extension AppRoute {
    init(_ target: CalendarTarget) {
        switch target {
        case .workout(let id): self = .workout(id)
        case .session(let id): self = .session(id)
        case .goal(let id): self = .goal(id)
        }
    }
}

enum AppTab: Hashable {
    case home, calendar, goals, more
}

/// The selected tab and what is open on each.
@MainActor
@Observable
final class AppNavigator {
    var tab = AppTab.home
    var homePath: [AppRoute] = []
    var calendarPath: [AppRoute] = []
    var goalsPath: [AppRoute] = []
    var morePath: [AppRoute] = []
    /// What the Calendar tab shows, like the web app's address.
    var calendar = CalendarSelection()

    /// Shows the Calendar tab at a week or month; a nil date is today.
    func openCalendar(_ mode: CalendarViewMode = .week, date: CalendarDate? = nil) {
        calendar = CalendarSelection(mode: mode, date: date)
        calendarPath = []
        tab = .calendar
    }

    /// Opens a screen on the current tab. Calendar and Goals are tabs of their own.
    func open(_ route: AppRoute) {
        switch route {
        case .calendar: openCalendar()
        case .goals: tab = .goals
        default:
            switch tab {
            case .home: homePath.append(route)
            case .calendar: calendarPath.append(route)
            case .goals: goalsPath.append(route)
            case .more: morePath.append(route)
            }
        }
    }
}
