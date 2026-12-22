import SwiftUI

/// The screen behind each route. Screens that are not built yet say so.
struct RouteDestination: View {
    let route: AppRoute

    var body: some View {
        switch route {
        case .session:
            // The workout in progress is this screen, so its bar is left off.
            PlaceholderView(
                title: "Workout in progress", message: "Logging a workout comes in a later update.",
                hint: "Log it in the web app for now.")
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
        case .workout: "Workout details come in a later update."
        case .activity: "Activities come in a later update."
        case .goal: "Goal details come in a later update."
        case .newWorkout: "Planning a workout comes in a later update."
        default: "This screen comes in a later update."
        }
    }
}
