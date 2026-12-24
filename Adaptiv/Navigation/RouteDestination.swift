import AdaptivKit
import SwiftUI

/// The screen behind each route. Screens that are not built yet say so.
struct RouteDestination: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .recovery:
            RecoveryScreen()
        case .history:
            HistoryScreen()
        case .activities:
            ActivitiesScreen()
        case .exercises:
            ExercisesScreen()
        case .exercise(let id):
            ExerciseScreen(id: id)
                .id(id)
        case .records:
            RecordsScreen()
        case .activity(let id):
            ActivityScreen(id: id)
                .id(id)
        case .workout(let id):
            WorkoutScreen(id: id)
        case .session(let id):
            // The bar of the workout this screen shows is left off.
            SessionScreen(id: id)
                .id(id)
        case .newWorkout(let date):
            NewWorkoutScreen(date: date)
        // The builders have no active-workout bar: nothing is opened over unsaved changes.
        case .newWorkoutType(.strength, let date):
            StrengthBuilderScreen(target: .create(date))
        case .newWorkoutType(let type, let date):
            // Every other type is named after its sport.
            CardioBuilderScreen(model: .cardio(Sport(rawValue: type.rawValue) ?? .other, .create(date)))
        case .editWorkout(let id):
            EditWorkoutScreen(id: id)
        case .workouts:
            TemplateListScreen()
        case .template(let id):
            TemplateDetailScreen(id: id)
        case .newTemplate:
            NewTemplateScreen()
        case .newTemplateType(.strength):
            StrengthBuilderScreen(target: .createTemplate)
        case .newTemplateType(let type):
            CardioBuilderScreen(model: .cardio(Sport(rawValue: type.rawValue) ?? .other, .createTemplate))
        case .newTemplateFrom(let seed):
            if case .cardio(let sport, _) = seed.workout.content {
                CardioBuilderScreen(model: .cardio(sport.value ?? .other, .createTemplate, seed: seed))
            } else {
                StrengthBuilderScreen(model: .strength(.createTemplate, seed: seed))
            }
        case .editTemplate(let id):
            EditTemplateScreen(id: id)
        case .goals:
            GoalsScreen()
        case .goal(let id):
            GoalDetailScreen(id: id)
                .id(id)
        // Forms have no active-workout bar, as the builders.
        case .newGoal:
            GoalFormScreen(goalID: nil)
        case .editGoal(let id):
            GoalFormScreen(goalID: id)
        case .planRequest(let id):
            PlanRequestScreen(goalID: id)
        case .planReview(let goalID, let proposalID):
            PlanReviewScreen(goalID: goalID, proposalID: proposalID)
                .id(proposalID)
        // Without the active-workout bar, as the review of a plan.
        case .coachProposal(let id):
            ProposalScreen(id: id)
                .id(id)
        case .coach:
            CoachScreen()
        case .coachReports(let before):
            CoachReportsScreen(before: before)
                .id(before)
        case .coachReport(let id):
            CoachReportScreen(id: id)
                .id(id)
        case .coachMemory:
            CoachMemoryScreen()
        case .widgets:
            WidgetsScreen()
        case .usage:
            UsageScreen()
        case .integrations:
            IntegrationsScreen()
        case .export:
            ExportScreen()
        case .settings:
            SettingsPageView(page: .coach)
        case .settingsPage(let page):
            SettingsPageView(page: page)
        case .weight:
            WeightScreen()
        default:
            PlaceholderView(title: title, message: message)
        }
    }

    private var title: String {
        switch route {
        case .workout: "Workout"
        case .session: "Workout"
        case .activity: "Activity"
        case .activities: "Garmin activities"
        case .goal: "Goal"
        case .template: "General workout"
        case .newTemplate, .newTemplateType, .newTemplateFrom: "New workout"
        case .editTemplate: "Edit workout"
        case .editWorkout: "Edit workout"
        case .newWorkoutType(let type, _): "New \(type.label.lowercased()) workout"
        case .goals: "Goals"
        case .newGoal: "New goal"
        case .editGoal: "Edit goal"
        case .planRequest: "Plan with your coach"
        case .planReview: "Review plan"
        case .recovery: "Recovery"
        case .calendar: "Calendar"
        case .newWorkout: "New workout"
        case .history: "History"
        case .records: "Records"
        case .coach: "Coach"
        case .coachMemory: "What your coach knows"
        case .coachReports: "Coach reviews"
        case .coachReport: "Coach review"
        case .coachProposal: "Proposed change"
        case .workouts: "Workouts"
        case .exercises: "Exercises"
        case .exercise: "Exercise"
        case .widgets: "Widgets"
        case .integrations: "Integrations"
        case .export: "Export data"
        case .usage: "Usage"
        case .settings: "Settings"
        case .settingsPage(let page): page.title
        case .weight: "Weight"
        }
    }

    private var message: String { "This screen comes in a later update." }
}
