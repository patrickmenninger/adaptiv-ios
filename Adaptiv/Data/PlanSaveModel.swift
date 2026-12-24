import AdaptivKit
import Foundation
import Observation

/// Saves a workout of a builder. A write is never sent twice: after a lost answer to an edit the
/// workout is read again, and `PlanSaves` decides; a lost create says that it may have been saved.
@MainActor
@Observable
final class PlanSaveModel {
    struct Failure: Equatable {
        var message: String
        var details: [String] = []
        /// The workout changed on the server, so the latest version can be loaded instead.
        var canReload = false
        /// A start was refused because this workout is running.
        var running: UUID?
    }

    private(set) var isSaving = false
    var failure: Failure?

    /// - Returns: what was created, or nil with `failure` set.
    func create(_ body: CreateWorkoutBody, api: APIClient, changes: DataChanges) async -> PlannedDates? {
        guard !isSaving else { return nil }
        isSaving = true
        failure = nil
        defer { isSaving = false }

        do throws(WriteFailure) {
            return try await api.createWorkout(body)
        } catch {
            if error.requiresReload { changes.changed() }
            if case .uncertain = error {
                failure = Failure(message: PlanSaves.createUnsure)
            } else {
                failure = Self.describe(error)
            }
            return nil
        }
    }

    /// - Returns: whether the changes are saved; `failure` says why not.
    func revise(_ id: UUID, _ body: ReviseBody, api: APIClient, changes: DataChanges) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        failure = nil
        defer { isSaving = false }

        do throws(WriteFailure) {
            _ = try await api.reviseWorkout(id, body)
            return true
        } catch {
            var result = Self.describe(error)
            if case .uncertain = error {
                switch await readBack(id, body, api: api) {
                case .saved: return true
                case let failed: result = failed.failure
                }
            }
            if case .conflict = error { result.canReload = true }
            if error.requiresReload { changes.changed() }
            failure = result
            return false
        }
    }

    /// - Returns: the new general workout, or nil with `failure` set.
    func createTemplate(_ workout: WorkoutDraft, api: APIClient, changes: DataChanges) async -> UUID? {
        guard !isSaving else { return nil }
        isSaving = true
        failure = nil
        defer { isSaving = false }

        do throws(WriteFailure) {
            return try await api.createTemplate(TemplateBody(workout: workout)).id
        } catch {
            if error.requiresReload { changes.changed() }
            if case .uncertain = error {
                failure = Failure(message: TemplateSaves.createUnsure)
            } else {
                failure = Self.describe(error)
            }
            return nil
        }
    }

    /// - Parameter loadedAt: When the version that was edited had last changed.
    /// - Returns: whether the changes are saved; `failure` says why not.
    func updateTemplate(
        _ id: UUID, _ workout: WorkoutDraft, loadedAt: Instant, api: APIClient, changes: DataChanges
    ) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        failure = nil
        defer { isSaving = false }

        do throws(WriteFailure) {
            _ = try await api.updateTemplate(id, TemplateBody(workout: workout))
            return true
        } catch {
            var result = Self.describe(error)
            if case .uncertain = error {
                do {
                    let view = try await api.read(ViewRequest<TemplateDetailViewData>.template(id))
                    switch TemplateSaves.update(workout, loadedAt: loadedAt, stored: view.template) {
                    case .saved: return true
                    case .notSaved: result = Failure(message: TemplateSaves.updateNotSaved)
                    case .outdated: result = Failure(message: TemplateSaves.updateOutdated, canReload: true)
                    }
                } catch {
                    result = Failure(message: TemplateSaves.updateUnsure)
                }
            }
            if case .conflict = error { result.canReload = true }
            if error.requiresReload { changes.changed() }
            failure = result
            return false
        }
    }

    /// - Returns: the running session, or nil with `failure` set.
    func start(
        _ body: StartAdhocBody, api: APIClient, logs: SessionLogStore, changes: DataChanges
    ) async -> UUID? {
        guard !isSaving else { return nil }
        isSaving = true
        failure = nil
        defer { isSaving = false }

        do throws(WriteFailure) {
            let id = try await api.startAdhoc(body).sessionId
            logs.noteStarted(id)
            return id
        } catch {
            var result = Self.describe(error)
            if case .uncertain = error {
                do {
                    let view = try await api.activeSession()
                    if let id = StartRules.started(view) {
                        logs.noteStarted(id)
                        changes.changed()
                        return id
                    }
                    result = Failure(message: StartRules.notStarted)
                } catch {
                    result = Failure(message: StartRules.unsure)
                }
            } else if case .conflict = error {
                // Another workout may be running; a failure to ask leaves only the server's sentence.
                result.running = (try? await api.activeSession())?.session?.id
            }
            if error.requiresReload { changes.changed() }
            failure = result
            return nil
        }
    }

    private enum ReadBack {
        case saved
        case failed(Failure)

        var failure: Failure {
            switch self {
            case .saved: Failure(message: PlanSaves.reviseUnsure)
            case .failed(let failure): failure
            }
        }
    }

    private func readBack(_ id: UUID, _ body: ReviseBody, api: APIClient) async -> ReadBack {
        do {
            let view = try await api.read(ViewRequest<WorkoutViewData>.workout(id))
            switch PlanSaves.revise(body.workout, expectedRevision: body.expectedRevision, stored: view.workout) {
            case .saved: return .saved
            case .notSaved: return .failed(Failure(message: PlanSaves.reviseNotSaved))
            case .outdated: return .failed(Failure(message: PlanSaves.reviseOutdated, canReload: true))
            }
        } catch APIError.notFound {
            return .failed(Failure(message: "This workout no longer exists."))
        } catch {
            return .failed(Failure(message: PlanSaves.reviseUnsure))
        }
    }

    /// The server's sentence and lines, where it sent them.
    private static func describe(_ error: WriteFailure) -> Failure {
        if case .refused(let message, let details, _) = error, !details.isEmpty {
            return Failure(message: message ?? error.userFacingError.message, details: details)
        }
        return Failure(message: error.userFacingError.message)
    }
}
