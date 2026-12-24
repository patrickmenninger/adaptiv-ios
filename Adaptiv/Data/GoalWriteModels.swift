import AdaptivKit
import Foundation
import Observation
import os

extension AppDependencies {
    /// After a goal write the saved Home and Goals copies are wrong, whether or not their screens are
    /// open.
    func outdateGoalViews(userId: String) async {
        guard let ticket = await cache.ticket(for: userId) else { return }
        do {
            try await cache.markOutdated(GoalsViewData.self, ticket: ticket)
            try await cache.markOutdated(HomeViewData.self, ticket: ticket)
        } catch {
            Logger(subsystem: "Adaptiv", category: "cache")
                .error("Marking a view failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}

/// The changes made on a goal's page. A write is never sent twice: after a lost answer the goal is
/// read again, and `GoalWrite` decides.
@MainActor
@Observable
final class GoalWriteModel {
    enum Outcome {
        case done(String)
        case failed(String)
        /// Another write is running, so this one was not sent.
        case ignored
    }

    private(set) var running: GoalWrite?

    func perform(
        _ write: GoalWrite, goalID: UUID, userId: String, dependencies: AppDependencies, changes: DataChanges
    ) async -> Outcome {
        guard running == nil else { return .ignored }
        running = write
        defer { running = nil }
        let api = dependencies.api

        do throws(WriteFailure) {
            let message = try await send(write, goalID: goalID, api: api)
            await dependencies.outdateGoalViews(userId: userId)
            changes.changed()
            return .done(message)
        } catch {
            var outcome = Outcome.failed(error.userFacingError.message)
            if case .uncertain = error {
                outcome = .failed(write.unsure)
                if let view = try? await api.read(ViewRequest<GoalViewData>.goal(goalID)), write.tookEffect(in: view) {
                    outcome = .done(Self.message(write, in: view))
                }
            }
            if error.requiresReload {
                await dependencies.outdateGoalViews(userId: userId)
                changes.changed()
            }
            return outcome
        }
    }

    private func send(_ write: GoalWrite, goalID: UUID, api: APIClient) async throws(WriteFailure) -> String {
        switch write {
        case .status(let status):
            let result = try await api.setGoalStatus(goalID, status)
            return GoalPage.statusChanged(result.status.rawValue)
        case .makePrimary:
            let result = try await api.makeGoalPrimary(goalID)
            return GoalPage.madePrimary(startsLater: result.startsLater)
        case .createMilestone(let body, _):
            _ = try await api.createMilestone(goalID: goalID, body)
            return Self.milestoneSaved
        case .updateMilestone(let id, let body):
            _ = try await api.updateMilestone(goalID: goalID, milestoneID: id, body)
            return Self.milestoneSaved
        case .deleteMilestone(let id):
            _ = try await api.deleteMilestone(goalID: goalID, milestoneID: id)
            return Self.milestoneDeleted
        }
    }

    private static let milestoneSaved = "Milestone saved."
    private static let milestoneDeleted = "Milestone deleted."

    /// What to say about a write whose answer was lost but which shows in the goal.
    private static func message(_ write: GoalWrite, in view: GoalViewData) -> String {
        switch write {
        case .status: return GoalPage.statusChanged(view.goal.status.rawValue)
        case .makePrimary:
            let later = view.goal.startDate.flatMap { $0 > view.today ? $0 : nil }
            return GoalPage.madePrimary(startsLater: later)
        case .createMilestone, .updateMilestone: return milestoneSaved
        case .deleteMilestone: return milestoneDeleted
        }
    }
}

/// Saves the goal form.
@MainActor
@Observable
final class GoalSaveModel {
    struct Failure: Equatable {
        var message: String
        var details: [String] = []
        /// The goal changed on the server, so the latest version can be loaded instead.
        var canReload = false
    }

    private(set) var isSaving = false
    var failure: Failure?

    /// - Parameter existing: The goals there were before, to recognise the new one after a lost answer.
    /// - Returns: the new goal, or nil with `failure` set.
    func create(
        _ body: GoalBody, existing: Set<UUID>, userId: String, dependencies: AppDependencies, changes: DataChanges
    ) async -> UUID? {
        guard !isSaving else { return nil }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let api = dependencies.api

        do throws(WriteFailure) {
            let id = try await api.createGoal(body).id
            await dependencies.outdateGoalViews(userId: userId)
            changes.changed()
            return id
        } catch {
            var result = Self.describe(error)
            var created: UUID?
            if case .uncertain = error {
                result = Failure(message: GoalSaves.createUnsure)
                if let goals = try? await api.fetch(GoalsViewData.self).value {
                    created = GoalSaves.created(body, existing: existing, in: goals)
                }
            }
            if error.requiresReload {
                await dependencies.outdateGoalViews(userId: userId)
                changes.changed()
            }
            if created == nil { failure = result }
            return created
        }
    }

    /// - Parameter loadedAt: `updatedAt` of the version that was edited, as received.
    /// - Returns: whether the changes are saved; `failure` says why not.
    func update(
        _ id: UUID, _ body: GoalBody, loadedAt: String, userId: String, dependencies: AppDependencies,
        changes: DataChanges
    ) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let api = dependencies.api

        do throws(WriteFailure) {
            _ = try await api.updateGoal(id, GoalUpdateBody(goal: body, expectedUpdatedAt: loadedAt))
            await dependencies.outdateGoalViews(userId: userId)
            changes.changed()
            return true
        } catch {
            var result = Self.describe(error)
            var isSaved = false
            if case .uncertain = error {
                do {
                    let view = try await api.read(ViewRequest<GoalViewData>.goal(id))
                    switch GoalSaves.update(body, loadedAt: loadedAt, stored: view.goal) {
                    case .saved: isSaved = true
                    case .notSaved: result = Failure(message: GoalSaves.updateNotSaved)
                    case .outdated: result = Failure(message: GoalSaves.updateOutdated, canReload: true)
                    }
                } catch {
                    result = Failure(message: GoalSaves.updateUnsure)
                }
            }
            if case .conflict = error { result.canReload = true }
            if error.requiresReload {
                await dependencies.outdateGoalViews(userId: userId)
                changes.changed()
            }
            if !isSaved { failure = result }
            return isSaved
        }
    }

    private static func describe(_ error: WriteFailure) -> Failure {
        var failure = Failure(message: error.userFacingError.message)
        if case .refused(_, let details, _) = error { failure.details = details }
        return failure
    }
}
