import ActivityKit
import AdaptivKit
import Foundation

/// The Live Activities of running workouts. UI tests record them instead.
protocol WorkoutActivityHosting: Sendable {
    /// False when the athlete turned Live Activities off.
    var areEnabled: Bool { get }
    /// The sessions with an activity that is showing.
    func sessions() -> [UUID]
    /// Only possible while the app is in the foreground.
    func start(_ sessionId: UUID, _ content: WorkoutActivityContent) throws
    func update(_ sessionId: UUID, _ content: WorkoutActivityContent) async
    /// At once, also from the Lock Screen.
    func end(_ sessionId: UUID) async
}

struct SystemWorkoutActivities: WorkoutActivityHosting {
    private typealias Running = Activity<WorkoutActivityAttributes>

    var areEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func sessions() -> [UUID] {
        Running.activities.filter { Self.isShowing($0.activityState) }.map(\.attributes.sessionId)
    }

    func start(_ sessionId: UUID, _ content: WorkoutActivityContent) throws {
        _ = try Running.request(
            attributes: WorkoutActivityAttributes(sessionId: sessionId), content: Self.wrapped(content),
            pushType: nil)
    }

    func update(_ sessionId: UUID, _ content: WorkoutActivityContent) async {
        var isUpdated = false
        for found in Running.activities
        where found.attributes.sessionId == sessionId && Self.isShowing(found.activityState) {
            // Xcode 26.4 and later refuse these awaits otherwise ("sending 'activity' risks causing data
            // races"). The value is used here only.
            nonisolated(unsafe) let activity = found
            // There is one per workout; any other is a leftover.
            if isUpdated {
                await activity.end(nil, dismissalPolicy: .immediate)
            } else {
                await activity.update(Self.wrapped(content))
                isUpdated = true
            }
        }
    }

    func end(_ sessionId: UUID) async {
        for found in Running.activities where found.attributes.sessionId == sessionId {
            nonisolated(unsafe) let activity = found
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func isShowing(_ state: ActivityState) -> Bool {
        state == .active || state == .stale
    }

    /// Stale when the rest or the timed step ends, which is how the activity changes without the app.
    private static func wrapped(_ content: WorkoutActivityContent) -> ActivityContent<WorkoutActivityContent> {
        ActivityContent(state: content, staleDate: content.resting?.endsAt ?? content.step?.endsAt)
    }
}
