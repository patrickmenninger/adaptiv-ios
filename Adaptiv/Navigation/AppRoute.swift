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
    case newGoal
    case editGoal(UUID)
    /// The coach's questions for a goal, and the review of a plan it proposed.
    case planRequest(UUID)
    case planReview(goalID: UUID, proposalID: UUID)
    case recovery
    case calendar
    case activities
    /// With the day it is meant for, if one was chosen.
    case newWorkout(CalendarDate?)
    /// The builder for a type chosen on "New workout".
    case newWorkoutType(PlanType, CalendarDate?)
    case history, records, coach, coachMemory, workouts, exercises
    /// The weekly reviews, from the newest or from a cursor, and one of them.
    case coachReports(before: String?)
    case coachReport(UUID)
    case coachProposal(UUID)
    case widgets, integrations, export, settings
    /// The month of weigh-ins, opened from Settings.
    case weight
    case usage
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

/// What a decided proposal leaves for the Coach page of its tab to say.
struct LeftCoachNotice: Equatable {
    let notice: CoachDoneNotice
    let tab: AppTab
}

/// The selected tab and what is open on each.
@MainActor
@Observable
final class AppNavigator {
    var tab = AppTab.home {
        didSet { if tab != oldValue { countTab() } }
    }
    var homePath: [AppRoute] = [] { didSet { count(oldValue, homePath) } }
    var calendarPath: [AppRoute] = [] { didSet { count(oldValue, calendarPath) } }
    var goalsPath: [AppRoute] = [] { didSet { count(oldValue, goalsPath) } }
    var morePath: [AppRoute] = [] { didSet { count(oldValue, morePath) } }
    /// What the Calendar tab shows, like the web app's address.
    var calendar = CalendarSelection()
    /// Something for a goal's page to say, left by a write; the page takes it.
    var goalNotice: GoalPageNotice?
    var coachNotice: LeftCoachNotice?

    /// Counts a screen that was opened, however that happened. Going back counts nothing.
    private func count(_ old: [AppRoute], _ new: [AppRoute]) {
        guard new.count > old.count, let feature = new.last?.feature else { return }
        Usage.count(feature)
    }

    private func countTab() {
        switch tab {
        case .home: Usage.count(.home)
        case .calendar: Usage.count(calendar.mode == .month ? .calendarMonth : .calendarWeek)
        case .goals: Usage.count(.goals)
        case .more: break
        }
    }

    /// Shows the Calendar tab at a week or month; a nil date is today.
    func openCalendar(_ mode: CalendarViewMode = .week, date: CalendarDate? = nil) {
        calendar = CalendarSelection(mode: mode, date: date)
        calendarPath = []
        tab = .calendar
    }

    /// Leaves a screen of the current tab, and whatever was opened on it.
    func close(_ route: AppRoute) {
        editPath { path in
            if let index = path.lastIndex(of: route) { path.removeSubrange(index...) }
        }
    }

    /// Puts another screen in the place of one of the current tab.
    func replace(_ route: AppRoute, with next: AppRoute) {
        editPath { path in
            if let index = path.lastIndex(of: route) { path.replaceSubrange(index..., with: [next]) }
        }
    }

    /// Leaves a decided proposal for the Coach page, which is opened if it is not under it.
    func showCoach(leaving proposal: AppRoute) {
        close(proposal)
        editPath { path in
            if let index = path.lastIndex(of: .coach) {
                path.removeSubrange((index + 1)...)
            } else {
                path.append(.coach)
            }
        }
    }

    private func editPath(_ change: (inout [AppRoute]) -> Void) {
        switch tab {
        case .home: change(&homePath)
        case .calendar: change(&calendarPath)
        case .goals: change(&goalsPath)
        case .more: change(&morePath)
        }
    }

    /// Leaves the review of a plan, and the questions under it, for the goal's page.
    func showGoal(_ goalID: UUID, leaving review: AppRoute) {
        close(review)
        close(.planRequest(goalID))
        let path =
            switch tab {
            case .home: homePath
            case .calendar: calendarPath
            case .goals: goalsPath
            case .more: morePath
            }
        if path.last != .goal(goalID) { open(.goal(goalID)) }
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
