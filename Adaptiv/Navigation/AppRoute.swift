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
    case template(UUID)
    /// The types of a new general workout, and the builder for one of them.
    case newTemplate
    case newTemplateType(PlanType)
    /// The builder of a new general workout, filled in from a finished one.
    case newTemplateFrom(TemplateSeed)
    case editTemplate(UUID)
    case editWorkout(UUID)
    case goals
    case recovery
    case calendar
    case activities
    /// With the day it is meant for, if one was chosen.
    case newWorkout(CalendarDate?)
    /// The builder for a type chosen on "New workout".
    case newWorkoutType(PlanType, CalendarDate?)
    case history, records, coach, coachMemory, workouts, exercises
    case integrations, export, settings
}

/// What a finished workout hands to the builder. One per session, which is what it is told apart by.
struct TemplateSeed: Hashable {
    let sessionId: UUID
    let workout: WorkoutDraft

    static func == (lhs: TemplateSeed, rhs: TemplateSeed) -> Bool { lhs.sessionId == rhs.sessionId }

    func hash(into hasher: inout Hasher) {
        hasher.combine(sessionId)
    }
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

    /// Leaves a screen of the current tab, and whatever was opened on it.
    func close(_ route: AppRoute) {
        func cut(_ path: inout [AppRoute]) {
            if let index = path.lastIndex(of: route) { path.removeSubrange(index...) }
        }
        switch tab {
        case .home: cut(&homePath)
        case .calendar: cut(&calendarPath)
        case .goals: cut(&goalsPath)
        case .more: cut(&morePath)
        }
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
