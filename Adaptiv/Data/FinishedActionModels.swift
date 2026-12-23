import AdaptivKit
import Foundation
import Observation

/// Sends "Edit time".
@MainActor
@Observable
final class TimesSaveModel {
    private(set) var isSaving = false
    private(set) var failure: String?

    /// - Returns: whether the times are saved; `failure` says why not.
    func save(_ id: UUID, _ form: EditTimeForm, api: APIClient, changes: DataChanges) async -> Bool {
        guard !isSaving else { return false }
        failure = nil
        let body: TimesBody
        do throws(EditTimeForm.Problem) {
            body = try form.body()
        } catch {
            failure = error.message
            return false
        }
        isSaving = true
        defer { isSaving = false }
        do throws(WriteFailure) {
            _ = try await api.saveSessionTimes(id, body)
            changes.changed()
            return true
        } catch {
            failure = error.userFacingError.message
            if error.requiresReload { changes.changed() }
            return false
        }
    }
}

/// Sends "Copy workout". A copy is never sent twice: after a lost answer the running workout is asked
/// for, as after a start.
@MainActor
@Observable
final class CopyWorkoutModel {
    private(set) var isCopying = false
    private(set) var failure: String?
    /// It may have been started and that could not be checked, so it is not offered again here.
    private(set) var isUnsure = false

    /// - Parameter runningBefore: The workout already running, which a lost copy cannot have made.
    /// - Returns: the new session, or nil with `failure` set.
    func copy(
        _ id: UUID, runningBefore: UUID?, api: APIClient, logs: SessionLogStore, changes: DataChanges
    ) async -> UUID? {
        guard !isCopying, !isUnsure else { return nil }
        isCopying = true
        failure = nil
        defer { isCopying = false }

        do throws(WriteFailure) {
            let new = try await api.copySession(id).sessionId
            logs.noteStarted(new)
            return new
        } catch {
            var message = error.userFacingError.message
            if case .uncertain = error {
                do {
                    let running = StartRules.started(try await api.activeSession())
                    if let running, running != runningBefore {
                        logs.noteStarted(running)
                        changes.changed()
                        return running
                    }
                    message = running == nil ? StartRules.notStarted : StartRules.blockedMessage
                } catch {
                    message = StartRules.unsure
                    isUnsure = true
                }
            }
            if error.requiresReload { changes.changed() }
            failure = message
            return nil
        }
    }
}
