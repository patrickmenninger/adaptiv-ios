import AdaptivKit
import Foundation
import Observation

/// A decision about a coach proposal and what it sends.
enum ProposalCommand: Sendable {
    case approve
    case reject(ProposalRejectBody)

    var write: ProposalWrite {
        switch self {
        case .approve: .approve
        case .reject: .reject
        }
    }
}

/// Sends a decision. It is never sent twice: after a lost answer the proposal is read again, and
/// `ProposalWrite` decides.
@MainActor
@Observable
final class ProposalWriteModel {
    enum Outcome {
        case done(CoachDoneNotice)
        case failed(String)
        /// Another decision is on its way, so this one was not sent.
        case ignored
    }

    private(set) var running: ProposalWrite?

    func perform(
        _ command: ProposalCommand, id: UUID, userId: String, dependencies: AppDependencies, changes: DataChanges
    ) async -> Outcome {
        guard running == nil else { return .ignored }
        running = command.write
        defer { running = nil }
        let api = dependencies.api

        do throws(WriteFailure) {
            let notice = try await send(command, id: id, api: api)
            await dependencies.outdatePlanViews(userId: userId)
            changes.changed()
            return .done(notice)
        } catch {
            var outcome = Outcome.failed(error.userFacingError.message)
            if case .uncertain = error {
                let view = try? await api.read(ViewRequest<ProposalViewData>.coachProposal(id))
                switch command.write.found(id, in: view) {
                case .done(let notice): outcome = .done(notice)
                case .failed(let message): outcome = .failed(message)
                }
            }
            if error.requiresReload {
                await dependencies.outdatePlanViews(userId: userId)
                changes.changed()
            }
            return outcome
        }
    }

    private func send(
        _ command: ProposalCommand, id: UUID, api: APIClient
    ) async throws(WriteFailure) -> CoachDoneNotice {
        switch command {
        case .approve:
            return CoachDoneNotice(approved: try await api.approveCoachProposal(id))
        case .reject(let body):
            _ = try await api.rejectCoachProposal(id, body)
            return CoachDoneNotice(text: CoachDoneNotice.rejected)
        }
    }
}
