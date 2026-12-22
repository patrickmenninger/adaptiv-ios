import AdaptivKit
import Foundation
import Observation

/// Discards the running session. The write is never sent twice: after a lost answer the running
/// session is read again.
@MainActor
@Observable
final class SessionDiscardModel {
    private(set) var isRunning = false
    private(set) var failure: String?

    /// - Returns: whether the session is gone, so that its screen can be left.
    func discard(
        _ sessionId: UUID, userId: String, api: APIClient, session: RemoteViewModel<ActiveSessionViewData>,
        changes: DataChanges
    ) async -> Bool {
        guard !isRunning else { return false }
        isRunning = true
        failure = nil
        defer { isRunning = false }

        do throws(WriteFailure) {
            _ = try await api.discardSession(sessionId)
            return true
        } catch {
            if error.requiresReload {
                let fresh = await session.load(userId: userId, api: api)
                if WorkoutWrites.isDiscarded(sessionId, failure: error, readBack: fresh) { return true }
                changes.changed()
            }
            failure = error.userFacingError.message
            return false
        }
    }
}
