import AdaptivKit
import Foundation
import Observation
import os

/// The `/coach` view, shared by the Coach page, the More tab's badge and Home's line: the saved copy
/// first, then the server.
@MainActor
@Observable
final class CoachModel {
    private(set) var state = ViewState<CoachViewData>()
    @ObservationIgnored private var userId: String?
    /// The revision the content was last fetched at.
    @ObservationIgnored private var fetchedRevision = 0
    /// Only the newest load may change the state.
    @ObservationIgnored private var latest = 0
    /// The load on its way, which another one that does not force can wait for.
    @ObservationIgnored private var running: (revision: Int, task: Task<Void, Never>)?

    /// Zero also while nothing is known, when nothing is shown either.
    var pendingCount: Int { state.content?.value.pending.count ?? 0 }

    /// The change that waits for a decision about one planned workout.
    func pendingChange(for workout: UUID) -> CoachViewData.ProposalRow? {
        state.content?.value.pending.first { $0.targetPlannedWorkoutId == workout }
    }

    func load(userId: String, dependencies: AppDependencies, revision: Int, force: Bool = false) async {
        if userId != self.userId {
            state.reset()
            self.userId = userId
            fetchedRevision = 0
            running = nil
        }
        if !force, let running, running.revision == revision {
            await running.task.value
            return
        }
        latest += 1
        let request = latest
        let task = Task {
            await fetch(request, userId: userId, dependencies: dependencies, revision: revision, force: force)
        }
        running = (revision, task)
        await task.value
        if request == latest { running = nil }
    }

    private func fetch(
        _ request: Int, userId: String, dependencies: AppDependencies, revision: Int, force: Bool
    ) async {
        let logger = Logger(subsystem: "Adaptiv", category: "cache")
        let changed = revision != fetchedRevision
        if changed, let ticket = await dependencies.cache.ticket(for: userId) {
            // A write made the saved copy wrong, also for a later launch.
            do {
                try await dependencies.cache.markOutdated(CoachViewData.self, ticket: ticket)
            } catch {
                logger.error("Marking a view failed: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        let loader = ViewLoader<CoachViewData>(api: dependencies.api, cache: dependencies.cache)
        await loader.load(
            userId: userId,
            force: force || changed,
            onCacheFailure: { error in
                logger.error("Saving a view failed: \(String(describing: type(of: error)), privacy: .public)")
            },
            apply: { event in
                guard request == self.latest else { return }
                switch event {
                case .fetched, .failed: self.fetchedRevision = revision
                default: break
                }
                self.state.apply(event)
            })
    }
}
