import AdaptivKit
import Foundation
import Observation

/// Sends one choice about the activity on screen and reads the activity again. A write is never sent
/// twice. What is shown comes from the activity as read, never from the answer of a write: the server
/// can answer 200 and have written nothing.
@MainActor
@Observable
final class ActivityLinkWriteModel {
    private(set) var running: ActivityLinkAction?
    /// Why the last choice did not go through; cleared by the next one.
    private(set) var message: String?
    /// The revision of `DataChanges` for which the activity was already read here.
    @ObservationIgnored private var loadedRevision: Int?

    /// Whether the screen can skip reading the activity for this revision. True once.
    func takeLoaded(revision: Int?) -> Bool {
        guard let revision, revision == loadedRevision else { return false }
        loadedRevision = nil
        return true
    }

    func perform(
        _ action: ActivityLinkAction, before: ActivityViewData, userId: String, api: APIClient,
        activity: RemoteViewModel<ActivityDetail>, changes: DataChanges
    ) async {
        guard running == nil else { return }
        running = action
        message = nil
        defer { running = nil }

        do throws(WriteFailure) {
            try await send(action, activityId: before.activity.id, api: api)
        } catch {
            var isDone = false
            if error.requiresReload {
                let fresh = await reload(userId: userId, api: api, activity: activity, changes: changes)
                // No answer came, but the activity shows what was asked for: it was saved.
                if case .uncertain = error, let fresh {
                    isDone = action.tookEffect(before: before, after: fresh.view)
                }
            }
            if !isDone { message = error.userFacingError.message }
            return
        }
        await reload(userId: userId, api: api, activity: activity, changes: changes)
    }

    @discardableResult
    private func reload(
        userId: String, api: APIClient, activity: RemoteViewModel<ActivityDetail>, changes: DataChanges
    ) async -> ActivityDetail? {
        let fresh = await activity.load(userId: userId, api: api)
        changes.changed()
        // After a failed read the screen's own load still tries.
        if fresh != nil { loadedRevision = changes.revision }
        return fresh
    }

    private func send(_ action: ActivityLinkAction, activityId: UUID, api: APIClient) async throws(WriteFailure) {
        switch action {
        case .confirm:
            _ = try await api.confirmActivityLink(activityId)
        case .reject:
            _ = try await api.rejectActivityLink(activityId)
        case .link(let target):
            _ = try await api.linkActivity(activityId, to: target)
        // The server removes a link, a "not a workout" mark and a rejection the same way.
        case .unlink, .undoDismiss, .removeRejection:
            _ = try await api.unlinkActivity(activityId)
        case .add:
            _ = try await api.addWorkoutFromActivity(activityId)
        case .replace(let planId):
            _ = try await api.replaceWithActivity(activityId, plannedWorkoutId: planId)
        case .dismiss:
            _ = try await api.dismissActivity(activityId)
        }
    }
}
