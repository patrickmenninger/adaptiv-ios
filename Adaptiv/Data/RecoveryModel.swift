import AdaptivKit
import Observation
import os

/// Recovery's two views. The health metrics have a saved copy per range; training load is Garmin
/// activity data, so it is only kept in memory.
@MainActor
@Observable
final class RecoveryModel {
    private(set) var state = RecoveryState()
    /// One per range, by its days, so that one range's load is never shown under another.
    private var loads: [Int: RemoteViewModel<RecoveryGarminViewData>] = [:]
    @ObservationIgnored private var userId: String?

    func select(_ range: RecoveryRange) {
        state.select(range)
    }

    /// The training load for an answer of that many days; nil if it was never asked for.
    func trainingLoad(days: Int) -> RemoteViewModel<RecoveryGarminViewData>? {
        loads[days]
    }

    func load(userId: String, dependencies: AppDependencies, force: Bool = false) async {
        let logger = Logger(subsystem: "Adaptiv", category: "cache")
        if userId != self.userId {
            // Another user. The first load keeps the range already chosen.
            if self.userId != nil {
                state.reset()
                loads = [:]
            }
            self.userId = userId
        }
        let range = state.range
        let garmin =
            loads[range.rawValue] ?? RemoteViewModel<RecoveryGarminViewData>(request: .recoveryGarmin(range))
        loads[range.rawValue] = garmin
        let api = dependencies.api
        async let trainingLoad = garmin.load(userId: userId, api: api)
        let request = state.begin()
        let loader = ViewLoader<RecoveryViewData>(
            api: api, cache: dependencies.cache, variant: .range(range))
        await loader.load(
            userId: userId,
            force: force,
            onCacheFailure: { error in
                logger.error("Saving a view failed: \(String(describing: type(of: error)), privacy: .public)")
            },
            apply: { event in
                self.state.apply(event, request: request)
            })
        _ = await trainingLoad
    }
}
