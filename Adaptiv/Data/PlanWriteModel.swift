import AdaptivKit
import Foundation
import Observation
import os

extension AppDependencies {
    /// After a write about a plan the saved Home, Goals and Coach copies are wrong.
    func outdatePlanViews(userId: String) async {
        await outdateGoalViews(userId: userId)
        guard let ticket = await cache.ticket(for: userId) else { return }
        do {
            try await cache.markOutdated(CoachViewData.self, ticket: ticket)
        } catch {
            Logger(subsystem: "Adaptiv", category: "cache")
                .error("Marking a view failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}

/// A plan write and what it sends.
enum PlanCommand: Sendable {
    case request(PlanRequestBody)
    case retry(UUID)
    case cancelRequest(UUID)
    case cancelPlan(UUID, PlanCancelBody)
    case accept(UUID, PlanDecisions)
    case reject(UUID, PlanRejectBody)
    case requestChanges(UUID, previousRequest: UUID?, PlanChangesBody)

    var write: PlanWrite {
        switch self {
        case .request: .request
        case .retry(let id): .retry(id)
        case .cancelRequest(let id): .cancelRequest(id)
        case .cancelPlan(let id, _): .cancelPlan(id)
        case .accept(let id, _): .accept(id)
        case .reject(let id, _): .reject(id)
        case .requestChanges(let id, let previous, _): .requestChanges(id, previousRequest: previous)
        }
    }
}

/// Sends the writes about a goal's plan. A write is never sent twice, and a plan request may start a
/// real coach run: after a lost answer the goal or the review is read again, and `PlanWrite` decides.
@MainActor
@Observable
final class PlanWriteModel {
    struct Failure {
        let message: String
        var details: [String] = []
        /// The questions the server refused.
        var questions: [String] = []
    }

    enum Outcome {
        case done(GoalPageNotice)
        case failed(Failure)
        /// Another write is running, so this one was not sent.
        case ignored
    }

    private(set) var running: PlanWrite?

    func perform(
        _ command: PlanCommand, goalID: UUID, userId: String, dependencies: AppDependencies, changes: DataChanges
    ) async -> Outcome {
        guard running == nil else { return .ignored }
        running = command.write
        defer { running = nil }
        let api = dependencies.api

        do throws(WriteFailure) {
            let notice = try await send(command, goalID: goalID, api: api)
            await dependencies.outdatePlanViews(userId: userId)
            changes.changed()
            return .done(notice)
        } catch {
            var outcome = Outcome.failed(Self.describe(error))
            var requiresReload = error.requiresReload
            if case .uncertain = error {
                let write = command.write
                outcome = .failed(Failure(message: write.unsure))
                if let message = await Self.found(write, goalID: goalID, api: api) {
                    var offersNewPlan = false
                    if case .cancelPlan = write { offersNewPlan = true }
                    outcome = .done(GoalPageNotice(goalID: goalID, text: message, offersNewPlan: offersNewPlan))
                }
                requiresReload = true
            }
            if requiresReload {
                await dependencies.outdatePlanViews(userId: userId)
                changes.changed()
            }
            return outcome
        }
    }

    /// What the server shows of a write whose answer was lost; nil when nothing, or it cannot be read.
    private static func found(_ write: PlanWrite, goalID: UUID, api: APIClient) async -> String? {
        switch write {
        case .accept(let id), .reject(let id):
            let request = ViewRequest<PlanReviewViewData>.planReview(goalID: goalID, proposalID: id)
            guard let view = try? await api.read(request) else { return nil }
            return write.shown(inReview: view)
        case .request, .retry, .cancelRequest, .cancelPlan, .requestChanges:
            guard let view = try? await api.read(ViewRequest<GoalViewData>.goal(goalID)) else { return nil }
            return write.shown(in: view)
        }
    }

    private func send(
        _ command: PlanCommand, goalID: UUID, api: APIClient
    ) async throws(WriteFailure) -> GoalPageNotice {
        switch command {
        case .request(let body):
            let message = PlanStartText.created(try await api.requestPlan(goalID: goalID, body).start)
            return GoalPageNotice(goalID: goalID, isError: message.isError, text: message.text)
        case .retry(let id):
            let message = PlanStartText.retried(try await api.retryPlanRequest(id).start)
            return GoalPageNotice(goalID: goalID, isError: message.isError, text: message.text)
        case .cancelRequest(let id):
            _ = try await api.cancelPlanRequest(id)
            return GoalPageNotice(goalID: goalID, text: "Request cancelled.")
        case .cancelPlan(let id, let body):
            let result = try await api.cancelPlan(id, body)
            return GoalPageNotice(
                goalID: goalID, text: PlanText.cancelled(skipped: result.skippedWorkouts), offersNewPlan: true)
        case .accept(let id, let body):
            _ = try await api.applyPlanProposal(id, body)
            return GoalPageNotice(goalID: goalID, text: PlanText.applied)
        case .reject(let id, let body):
            _ = try await api.rejectPlanProposal(id, body)
            return GoalPageNotice(goalID: goalID, text: PlanText.rejected)
        case .requestChanges(let id, _, let body):
            _ = try await api.requestPlanChanges(id, body)
            return GoalPageNotice(goalID: goalID, text: PlanText.changesRequested)
        }
    }

    private static func describe(_ error: WriteFailure) -> Failure {
        var failure = Failure(message: error.userFacingError.message)
        if case .refused(_, let details, let issues) = error {
            failure.details = details
            failure.questions = issues.compactMap { issue in
                if case .key(let id)? = issue.path.last { id } else { nil }
            }
        }
        return failure
    }
}
