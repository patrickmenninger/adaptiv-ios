#if DEBUG
import AdaptivKit
import Foundation

/// The weigh-in reminder as the UI tests run it: nothing reaches the system, so that iOS never asks for
/// permission. `ADAPTIV_UITEST_NOTIFICATIONS=blocked` refuses notifications.
enum UITestWeighIn {
    private static let environment = ProcessInfo.processInfo.environment
    private static let store = DefaultsWeighInStore(key: "weighInReminder-uitest")

    /// Once per launch.
    private static let resetIfAsked: Void = {
        if environment["ADAPTIV_UITEST_RESET"] == "1" { store.write(nil) }
    }()

    static func keeper() -> WeighInKeeper {
        _ = resetIfAsked
        return WeighInKeeper(
            notifications: UITestWeighInNotifications(isBlocked: environment["ADAPTIV_UITEST_NOTIFICATIONS"] == "blocked"),
            store: store)
    }
}

private actor UITestWeighInNotifications: WeighInNotifying {
    private var state: WeighInPermission
    private var scheduled: WeighInReminder?

    init(isBlocked: Bool) {
        state = isBlocked ? .denied : .notAsked
    }

    func permission() -> WeighInPermission { state }

    func requestPermission() {
        if state == .notAsked { state = .allowed }
    }

    func isScheduled() -> Bool { scheduled != nil }

    func schedule(_ reminder: WeighInReminder) { scheduled = reminder }

    func remove() { scheduled = nil }
}
#endif
