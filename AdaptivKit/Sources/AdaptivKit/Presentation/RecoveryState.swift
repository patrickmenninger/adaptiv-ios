import Foundation

/// What the Recovery screen holds while the range changes. The previous range's answer may stay on
/// screen, with its own dates, until the new one arrives; a late answer for another choice is dropped.
public struct RecoveryState: Sendable {
    public private(set) var range: RecoveryRange = .month
    public private(set) var view = ViewState<RecoveryViewData>()
    private var previous: ViewState<RecoveryViewData>.Content?
    private var latest = 0

    public init() {}

    /// The chosen range's answer, or until there is one the previous range's.
    public var content: ViewState<RecoveryViewData>.Content? {
        view.visibleContent ?? previous
    }

    public var error: UserFacingError? { view.error }

    public mutating func select(_ range: RecoveryRange) {
        guard range != self.range else { return }
        previous = content
        view = ViewState()
        self.range = range
        latest += 1
    }

    /// Starts a load of the chosen range; the number it returns goes back into `apply`.
    public mutating func begin() -> Int {
        latest += 1
        return latest
    }

    public mutating func apply(_ event: ViewEvent<RecoveryViewData>, request: Int) {
        guard request == latest else { return }
        view.apply(event)
        // The old range must not stand in for one that failed.
        if view.visibleContent != nil {
            previous = nil
        } else if case .failed = event {
            previous = nil
        }
    }

    /// Forgets everything, for another user.
    public mutating func reset() {
        self = RecoveryState()
    }
}
