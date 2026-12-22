import AdaptivKit
import Observation

/// A view that is only kept in memory: Garmin activities and the running workout, never written to
/// the device. Loading it again keeps what was there, and only the newest answer is taken.
@MainActor
@Observable
final class RemoteViewModel<Value: Sendable> {
    private(set) var state = RemoteState<Value>()
    @ObservationIgnored private var userId: String?
    @ObservationIgnored private let fetch: @Sendable (APIClient) async throws -> Value

    var value: Value? { state.value }

    init(fetch: @escaping @Sendable (APIClient) async throws -> Value) {
        self.fetch = fetch
    }

    /// - Returns: what this request got, or nil if it failed or was cancelled.
    @discardableResult
    func load(userId: String, api: APIClient) async -> Value? {
        if userId != self.userId {
            state.reset()
            self.userId = userId
        }
        let request = state.begin()
        do {
            let value = try await fetch(api)
            try Task.checkCancellation()
            state.succeed(value, request: request)
            return value
        } catch {
            state.fail(UserFacingError(error), request: request)
            return nil
        }
    }
}

extension RemoteViewModel where Value: APIView {
    convenience init() {
        self.init { api in try await api.fetch(Value.self).value }
    }
}

extension RemoteViewModel where Value: Decodable {
    /// For a view with a query or a path of its own.
    convenience init(request: ViewRequest<Value>) {
        self.init { api in try await api.read(request) }
    }
}
