import AdaptivKit
import Foundation
import Observation

/// One general workout's screen, with the page of past sessions it shows. Kept in memory only: its
/// sessions say what was done.
@MainActor
@Observable
final class TemplateModel {
    let id: UUID
    private(set) var state = RemoteState<TemplateDetailViewData>()
    /// The cursor of an older page of sessions; nil shows the newest.
    var before: String?

    init(id: UUID) {
        self.id = id
    }

    func load(userId: String, api: APIClient) async {
        let request = state.begin()
        do {
            let value = try await api.read(ViewRequest<TemplateDetailViewData>.template(id, before: before))
            try Task.checkCancellation()
            state.succeed(value, request: request)
        } catch {
            state.fail(UserFacingError(error), request: request)
        }
    }
}

/// Starts, archives and restores a general workout. A write is never sent twice: after a lost answer
/// the running workout, or the general workout, is read again.
@MainActor
@Observable
final class TemplateActionModel {
    enum Action { case start, archive, restore }

    private(set) var running: Action?
    var failure: String?

    /// - Returns: the running session, or nil with `failure` set.
    func start(_ id: UUID, api: APIClient, logs: SessionLogStore, changes: DataChanges) async -> UUID? {
        guard running == nil else { return nil }
        running = .start
        failure = nil
        defer { running = nil }

        do throws(WriteFailure) {
            let sessionId = try await api.startTemplate(id).sessionId
            logs.noteStarted(sessionId)
            return sessionId
        } catch {
            var message = error.userFacingError.message
            if case .uncertain = error {
                do {
                    if let session = StartRules.started(try await api.activeSession()) {
                        logs.noteStarted(session)
                        return session
                    }
                    message = StartRules.notStarted
                } catch {
                    message = StartRules.unsure
                }
            }
            // Also tells the bar about a workout that was started elsewhere.
            if error.requiresReload { changes.changed() }
            failure = message
            return nil
        }
    }

    /// - Returns: whether it is archived now.
    func archive(_ id: UUID, api: APIClient, changes: DataChanges) async -> Bool {
        await change(.archive, id, api: api, changes: changes)
    }

    /// - Returns: whether it is active again.
    func restore(_ id: UUID, api: APIClient, changes: DataChanges) async -> Bool {
        await change(.restore, id, api: api, changes: changes)
    }

    private func change(_ action: Action, _ id: UUID, api: APIClient, changes: DataChanges) async -> Bool {
        guard running == nil else { return false }
        running = action
        failure = nil
        defer { running = nil }

        do throws(WriteFailure) {
            if action == .archive {
                _ = try await api.archiveTemplate(id)
            } else {
                _ = try await api.restoreTemplate(id)
            }
            return true
        } catch {
            var message = error.userFacingError.message
            if case .uncertain = error {
                let isArchive = action == .archive
                do {
                    let view = try await api.read(ViewRequest<TemplateDetailViewData>.template(id))
                    if (view.template.archivedAt != nil) == isArchive { return true }
                    message = isArchive ? TemplateSaves.archiveNotDone : TemplateSaves.restoreNotDone
                } catch {
                    message = isArchive ? TemplateSaves.archiveUnsure : TemplateSaves.restoreUnsure
                }
            }
            if error.requiresReload { changes.changed() }
            failure = message
            return false
        }
    }
}

/// The "Assign to days" sheet: the days, then what to do about days that have a workout already.
@MainActor
@Observable
final class AssignModel {
    var days: [CalendarDate] = []
    var dayError: String?
    /// "HH:MM", or "" for none.
    var time = ""
    var goalId: UUID?
    var choices = ReplaceChoices()
    /// Nil while choosing days.
    private(set) var conflicts: [AssignConflictsViewData.Day]?
    private(set) var isBusy = false
    private(set) var isSaving = false
    private(set) var failure: String?

    func toggle(_ date: CalendarDate) {
        let result = DaySelection.toggle(date, in: days)
        days = result.selected
        dayError = result.error
    }

    func back() {
        conflicts = nil
        choices = ReplaceChoices()
        failure = nil
    }

    func refuse(_ message: String) {
        failure = message
    }

    /// The first step: asks which of the days have a workout, and assigns at once when none does.
    /// - Returns: what was added, if it went that far.
    func check(_ id: UUID, api: APIClient, changes: DataChanges) async -> AssignResult? {
        guard !isBusy else { return nil }
        isBusy = true
        failure = nil
        defer { isBusy = false }
        guard let found = await readConflicts(api: api) else { return nil }
        if found.isEmpty { return await send(id, api: api, changes: changes) }
        choices.prune(to: found)
        conflicts = found
        return nil
    }

    /// The second step.
    func assign(_ id: UUID, api: APIClient, changes: DataChanges) async -> AssignResult? {
        guard !isBusy else { return nil }
        isBusy = true
        failure = nil
        defer { isBusy = false }
        return await send(id, api: api, changes: changes)
    }

    private func readConflicts(api: APIClient) async -> [AssignConflictsViewData.Day]? {
        do {
            return try await api.read(ViewRequest<AssignConflictsViewData>.assignConflicts(dates: days)).days
        } catch {
            failure = "Could not check those days. \(UserFacingError(error)?.message ?? "Try again.")"
            return nil
        }
    }

    private func send(_ id: UUID, api: APIClient, changes: DataChanges) async -> AssignResult? {
        let body: AssignBody
        do throws(AssignRules.Problem) {
            body = try AssignRules.body(
                dates: days, time: time, goalId: goalId, replaceIds: choices.ids(in: conflicts ?? []))
        } catch {
            failure = error.message
            return nil
        }
        isSaving = true
        defer { isSaving = false }
        do throws(WriteFailure) {
            return try await api.assignTemplate(id, body)
        } catch {
            if error.requiresReload { changes.changed() }
            if case .uncertain = error {
                failure = TemplateSaves.assignUnsure
                return nil
            }
            let message = error.userFacingError.message
            // What is to be replaced changed: the days are listed again, and nothing is lost.
            if AssignRules.needsReview(message), let found = await readConflicts(api: api) {
                choices.prune(to: found)
                conflicts = found.isEmpty ? nil : found
            }
            failure = message
            return nil
        }
    }
}
