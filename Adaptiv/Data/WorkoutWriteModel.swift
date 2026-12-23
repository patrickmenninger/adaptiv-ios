import AdaptivKit
import Foundation
import Observation

/// Sends one action of the workout screen. A write is never sent twice: after a lost answer the
/// workout is read again, and `WorkoutWrites` decides.
@MainActor
@Observable
final class WorkoutWriteModel {
    struct Failure: Equatable {
        let command: WorkoutCommand
        let message: String
    }

    private(set) var running: WorkoutCommand?
    private(set) var failure: Failure?

    func clearFailure() {
        failure = nil
    }

    /// The caller tells `DataChanges` about a saved write once it has left what must not reload.
    func perform(
        _ command: WorkoutCommand, userId: String, api: APIClient, logs: SessionLogStore,
        workout: WorkoutModel, changes: DataChanges
    ) async -> WorkoutWriteResult {
        guard running == nil else { return .failed }
        running = command
        failure = nil
        defer { running = nil }

        do throws(WriteFailure) {
            let sessionId = try await send(command, id: workout.id, api: api)
            if let sessionId { logs.noteStarted(sessionId) }
            if case .delete = command {
                workout.markDeleted()
            } else {
                await workout.load(userId: userId, api: api)
            }
            return .done(sessionId: sessionId)
        } catch {
            var result = WorkoutWriteResult.failed
            if error.requiresReload {
                let readBack = await workout.load(userId: userId, api: api)
                result = WorkoutWrites.result(of: command, failure: error, readBack: readBack)
                if result == .failed {
                    changes.changed()
                } else if case .delete = command {
                    workout.markDeleted()
                }
            }
            if case .done(let started?) = result { logs.noteStarted(started) }
            if result == .failed {
                failure = Failure(command: command, message: error.userFacingError.message)
            }
            return result
        }
    }

    /// - Returns: the session a start made.
    private func send(_ command: WorkoutCommand, id: UUID, api: APIClient) async throws(WriteFailure) -> UUID? {
        switch command {
        case .start:
            return try await api.startSession(plannedWorkoutId: id).sessionId
        case .reschedule(let date, let reason, let revision):
            _ = try await api.rescheduleWorkout(
                id, RescheduleBody(expectedRevision: revision, date: date, reason: reason))
        case .skip(let reason):
            _ = try await api.skipWorkout(id, SkipBody(reason: reason))
        case .unskip:
            _ = try await api.unskipWorkout(id)
        case .delete(let revision):
            _ = try await api.deleteWorkout(id, DeleteBody(expectedRevision: revision))
        }
        return nil
    }
}
