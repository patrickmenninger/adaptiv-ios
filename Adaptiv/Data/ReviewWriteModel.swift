import AdaptivKit
import Foundation
import Observation

/// What to do with a Garmin activity.
enum ReviewChoice: Hashable {
    case complete(planId: UUID)
    case add
    case replace(planId: UUID)
    case dismiss
}

/// Sends one choice about an activity and reads the list again. A write is never sent twice.
@MainActor
@Observable
final class ReviewWriteModel {
    struct Failure: Equatable {
        let activityId: UUID
        let choice: ReviewChoice
        let message: String
    }

    private(set) var running: ReviewChoice?
    private(set) var failure: Failure?

    func clearFailure() {
        failure = nil
    }

    /// - Returns: whether the activity is dealt with, so that the sheet can close.
    func perform(
        _ choice: ReviewChoice, activityId: UUID, userId: String, api: APIClient,
        review: RemoteViewModel<GarminReviewViewData>, changes: DataChanges
    ) async -> Bool {
        guard running == nil else { return false }
        running = choice
        failure = nil
        defer { running = nil }

        do throws(WriteFailure) {
            try await send(choice, activityId: activityId, api: api)
        } catch {
            var isDone = false
            if error.requiresReload {
                let fresh = await review.load(userId: userId, api: api)
                changes.changed()
                // No answer came, but the activity no longer waits: it was saved.
                if case .uncertain = error, let fresh, !fresh.items.contains(where: { $0.id == activityId }) {
                    isDone = true
                }
            }
            if !isDone {
                failure = Failure(activityId: activityId, choice: choice, message: error.userFacingError.message)
            }
            return isDone
        }
        await review.load(userId: userId, api: api)
        changes.changed()
        return true
    }

    private func send(_ choice: ReviewChoice, activityId: UUID, api: APIClient) async throws(WriteFailure) {
        switch choice {
        case .complete(let planId):
            _ = try await api.completeFromActivity(activityId, plannedWorkoutId: planId)
        case .add:
            _ = try await api.addWorkoutFromActivity(activityId)
        case .replace(let planId):
            _ = try await api.replaceWithActivity(activityId, plannedWorkoutId: planId)
        case .dismiss:
            _ = try await api.dismissActivity(activityId)
        }
    }
}
