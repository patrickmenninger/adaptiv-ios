import AdaptivKit
import Foundation
import MetricKit

/// Counts what the app is used for (B7), so that what nobody uses can be cut. UI tests count nothing.
enum Usage {
    private static let counter: UsageCounter? = {
        #if DEBUG
        if UITestMode.scenario != nil { return nil }
        #endif
        return UsageCounter(file: URL.applicationSupportDirectory.appending(path: "Usage/counts.json"))
    }()

    static func count(_ feature: UsageFeature) {
        guard let counter else { return }
        Task(priority: .utility) { await counter.count(feature) }
    }

    /// Whenever the app is opened or left; what is not answered goes with the next one.
    static func send(_ api: APIClient) async {
        await counter?.send { try await api.sendUsage($0) }
    }
}

extension AppRoute {
    /// What opening this screen counts as. A session counts once its screen knows what kind it is.
    var feature: UsageFeature? {
        switch self {
        case .workout: .workoutPlanned
        case .session: nil
        case .activity: .activity
        case .exercise: .exercise
        case .goal: .goal
        case .template: .template
        case .newTemplate, .newWorkout: nil
        case .newTemplateType, .newTemplateFrom, .newWorkoutType: .workoutCreate
        case .editTemplate, .editWorkout: .workoutEdit
        case .goals: .goals
        case .newGoal, .editGoal: .goalEdit
        case .planRequest: .goalPlanRequest
        case .planReview: .goalPlanReview
        case .recovery: .recovery
        case .calendar: nil
        case .activities: .activities
        case .history: .history
        case .records: .records
        case .coach: .coach
        case .coachMemory: .coachMemory
        case .workouts: .workouts
        case .exercises: .exercises
        case .coachReports: .coachReviews
        case .coachReport: .coachReview
        case .coachProposal: .coachProposal
        case .integrations: .integrations
        case .export: .export
        case .settings: .settingsCoach
        case .settingsPage(let page): page.feature
        case .widgets: .widgets
        case .weight: .weight
        case .usage: .usage
        }
    }
}

/// Reports a crash or a hang of an earlier run: its kind and code, no stack and no text. iOS hands them over
/// at a later launch.
final class CrashReporter: NSObject, MXMetricManagerSubscriber {
    private let api: APIClient

    init(api: APIClient) {
        self.api = api
        super.init()
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }.map { crash in
            ProblemReport(
                .error, route: "app/\(crash.applicationVersion)", errorName: "crash",
                errorCode: "signal \(crash.signal?.intValue ?? -1) type \(crash.exceptionType?.intValue ?? -1)")
        }
        let hangs = payloads.flatMap { $0.hangDiagnostics ?? [] }.map { hang in
            ProblemReport(.error, route: "app/\(hang.applicationVersion)", errorName: "hang")
        }
        let api = api
        Task {
            // The log takes 20 a minute.
            for report in (crashes + hangs).prefix(10) { await api.report(report) }
        }
    }
}
