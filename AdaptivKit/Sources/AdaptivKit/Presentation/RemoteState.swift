import Foundation

/// What a screen holds for a view that is only kept in memory (Garmin activities, the running
/// workout). Only the newest request's answer is taken, and a failure keeps what was there.
public struct RemoteState<Value: Sendable>: Sendable {
    public private(set) var value: Value?
    public private(set) var error: UserFacingError?
    public private(set) var isFetching = false
    private var latest = 0

    public init() {}

    /// Nothing to show yet and no failure to report.
    public var isLoading: Bool { value == nil && error == nil }

    /// Starts a request; the number it returns goes back into `finish`.
    public mutating func begin() -> Int {
        latest += 1
        isFetching = true
        error = nil
        return latest
    }

    public mutating func succeed(_ value: Value, request: Int) {
        guard request == latest else { return }
        self.value = value
        error = nil
        isFetching = false
    }

    /// - Parameter failure: Nil for a cancelled request.
    public mutating func fail(_ failure: UserFacingError?, request: Int) {
        guard request == latest else { return }
        error = failure
        isFetching = false
    }

    /// Forgets everything, for another user. Answers still on their way are ignored.
    public mutating func reset() {
        value = nil
        error = nil
        isFetching = false
        latest += 1
    }
}
