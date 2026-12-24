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
    /// The builder of a new general workout.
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
    case widgets, integrations, export
    /// The Coach page of the settings, which the coach's own page links to.
    case settings
    case settingsPage(SettingsPage)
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
    /// Forms and decisions, where no tab may drop a half-filled one, and pages with a button at the bottom.
    var hidesNavBar: Bool {
        switch self {
        case .newWorkoutType, .newTemplateType, .newTemplateFrom, .editTemplate, .editWorkout, .newGoal, .editGoal,
            .planRequest, .planReview, .coachProposal,
            // Their own button stands there.
            .workout, .template:
            true
        default: false
        }
    }

    init(_ target: CalendarTarget) {
        switch target {
        case .workout(let id): self = .workout(id)
        case .session(let id): self = .session(id)
        case .goal(let id): self = .goal(id)
        }
    }
}

enum AppTab: Hashable {
    case home, calendar, workouts, settings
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
    /// The workout in progress covers the bar.
    var hidesBar = false
    var tab = AppTab.home {
        didSet { if tab != oldValue { countTab() } }
    }
    var homePath: [AppRoute] = [] { didSet { count(oldValue, homePath) } }
    var calendarPath: [AppRoute] = [] { didSet { count(oldValue, calendarPath) } }
    var workoutsPath: [AppRoute] = [] { didSet { count(oldValue, workoutsPath) } }
    var settingsPath: [AppRoute] = [] { didSet { count(oldValue, settingsPath) } }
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
        case .workouts: Usage.count(.workouts)
        case .settings: Usage.count(.settings)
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
        case .workouts: change(&workoutsPath)
        case .settings: change(&settingsPath)
        }
    }

    /// Leaves the review of a plan, and the questions under it, for the goal's page.
    func showGoal(_ goalID: UUID, leaving review: AppRoute) {
        close(review)
        close(.planRequest(goalID))
        if path.last != .goal(goalID) { open(.goal(goalID)) }
    }

    /// What is open on the current tab.
    var path: [AppRoute] {
        switch tab {
        case .home: homePath
        case .calendar: calendarPath
        case .workouts: workoutsPath
        case .settings: settingsPath
        }
    }

    /// A tap on a tab: the current one goes back to its first page.
    func select(_ tab: AppTab) {
        if self.tab == tab { editPath { $0 = [] } } else { self.tab = tab }
    }

    /// Opens a screen on the current tab. The calendar is a tab of its own.
    func open(_ route: AppRoute) {
        switch route {
        case .calendar: openCalendar()
        default:
            switch tab {
            case .home: homePath.append(route)
            case .calendar: calendarPath.append(route)
            case .workouts: workoutsPath.append(route)
            case .settings: settingsPath.append(route)
            }
        }
    }
}
