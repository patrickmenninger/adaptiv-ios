import AdaptivKit
import SwiftUI

/// The screen behind each route. Screens that are not built yet say so.
struct RouteDestination: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .workout(let id):
            WorkoutScreen(id: id)
                .activeWorkoutBar()
        case .session(let id):
            // The bar of the workout this screen shows is left off.
            SessionScreen(id: id)
                .activeWorkoutBar(hiding: id)
        case .newWorkout(let date):
            NewWorkoutScreen(date: date)
                .activeWorkoutBar()
        // The builders have no active-workout bar: nothing is opened over unsaved changes.
        case .newWorkoutType(.strength, let date):
            StrengthBuilderScreen(target: .create(date))
        case .newWorkoutType(let type, let date):
            // Every other type is named after its sport.
            CardioBuilderScreen(model: .cardio(Sport(rawValue: type.rawValue) ?? .other, .create(date)))
        case .editWorkout(let id):
            EditWorkoutScreen(id: id)
        default:
            PlaceholderView(title: title, message: message)
                .activeWorkoutBar()
        }
    }

    private var title: String {
        switch route {
        case .workout: "Workout"
        case .session: "Workout in progress"
        case .activity: "Activity"
        case .goal: "Goal"
        case .exercise: "Exercise"
        case .template: "General workout"
        case .editWorkout: "Edit workout"
        case .newWorkoutType(let type, _): "New \(type.label.lowercased()) workout"
        case .goals: "Goals"
        case .recovery: "Recovery"
        case .calendar: "Calendar"
        case .newWorkout: "New workout"
        case .history: "History"
        case .records: "Records"
        case .coach: "Coach"
        case .coachMemory: "What your coach knows"
        case .workouts: "Workouts"
        case .exercises: "Exercises"
        case .integrations: "Integrations"
        case .export: "Export data"
        case .settings: "Settings"
        }
    }

    private var message: String {
        switch route {
        case .exercise: "Exercise pages come in a later update."
        case .template: "General workouts come in a later update."
        case .activity: "Activities come in a later update."
        case .goal: "Goal details come in a later update."
        default: "This screen comes in a later update."
        }
    }
}
