import AdaptivKit
import Foundation
import Observation

/// One planned workout, kept in memory only: it can hold Garmin activity data, never written to the
/// device. Only the newest answer is taken.
@MainActor
@Observable
final class WorkoutModel {
    let id: UUID
    private(set) var state = RemoteState<WorkoutViewData>()
    @ObservationIgnored private var userId: String?
    /// The workout was deleted from here, so it is not asked for again.
    @ObservationIgnored private var isDeleted = false

    init(id: UUID) {
        self.id = id
    }

    /// - Returns: what this request got, which a write with a lost answer is judged by.
    @discardableResult
    func load(userId: String, api: APIClient) async -> WorkoutReadBack {
        if isDeleted { return .gone }
        if userId != self.userId {
            state.reset()
            self.userId = userId
        }
        let request = state.begin()
        do {
            let view = try await api.read(ViewRequest<WorkoutViewData>.workout(id))
            try Task.checkCancellation()
            state.succeed(view, request: request)
            return .found(view)
        } catch APIError.notFound {
            state.remove(UserFacingError(APIError.notFound), request: request)
            return .gone
        } catch {
            state.fail(UserFacingError(error), request: request)
            return .failed
        }
    }

    func markDeleted() {
        isDeleted = true
    }
}
