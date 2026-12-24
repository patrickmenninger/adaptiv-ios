import AdaptivKit
import Observation
import os

/// The Goals list's view: the saved copy first, then the server.
@MainActor
@Observable
final class GoalsModel {
    private(set) var state = ViewState<GoalsViewData>()
    @ObservationIgnored private var userId: String?
    /// The revision the content was last fetched at.
    @ObservationIgnored private var fetchedRevision = 0
    /// Only the newest load may change the state.
    @ObservationIgnored private var latest = 0

    func load(userId: String, dependencies: AppDependencies, revision: Int, force: Bool = false) async {
        let logger = Logger(subsystem: "Adaptiv", category: "cache")
        if userId != self.userId {
            state.reset()
            self.userId = userId
            fetchedRevision = 0
        }
        latest += 1
        let request = latest
        let changed = revision != fetchedRevision
        if changed, let ticket = await dependencies.cache.ticket(for: userId) {
            // A write made the saved copy wrong, also for a later launch.
            do {
                try await dependencies.cache.markOutdated(GoalsViewData.self, ticket: ticket)
            } catch {
                logger.error("Marking a view failed: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        let loader = ViewLoader<GoalsViewData>(api: dependencies.api, cache: dependencies.cache)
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
