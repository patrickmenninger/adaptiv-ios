import AdaptivKit
import Foundation
@preconcurrency import UserNotifications
import os

/// Whether the app may show notifications.
enum RestPermission: Sendable {
    case notAsked, allowed, denied
}

/// The local notifications the workout needs. UI tests record them instead.
protocol RestNotifying: Sendable {
    func permission() async -> RestPermission
    func requestPermission() async
    /// Replaces what is pending or delivered under the same identifier.
    func schedule(_ notification: WorkoutNotification) async throws
    /// Pending and delivered.
    func remove(_ identifier: String) async
    /// Of what is pending or delivered.
    func identifiers() async -> [String]
}

/// The system's notification centre. Ordinary alerts with the default sound: time-sensitive and
/// critical ones need entitlements a free account may not have.
struct SystemRestNotifications: RestNotifying {
    private static let logger = Logger(subsystem: "Adaptiv", category: "notifications")

    func permission() async -> RestPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return switch settings.authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async {
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            Self.logger.error("Asking for notifications failed: \(String(describing: error), privacy: .public)")
        }
    }

    func schedule(_ notification: WorkoutNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        // The trigger refuses a time that is not ahead.
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(0.1, notification.endsAt.timeIntervalSinceNow), repeats: false)
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [notification.identifier])
        try await center.add(
            UNNotificationRequest(identifier: notification.identifier, content: content, trigger: trigger))
    }

    func remove(_ identifier: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func identifiers() async -> [String] {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier)
        return pending + delivered
    }
}

/// With the app in front the end of a rest is heard and no banner is shown: the screen shows it. The
/// weigh-in reminder shows its banner, and a tap on it opens the Weight page.
/// Bound to no actor, and with the completion handler: the system may call it on any thread, and the async
/// form is known to trap in Swift 6 when it does.
final class RestNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    /// The centre holds its delegate weakly.
    static let shared = RestNotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isWeighIn = notification.request.identifier == WeighInReminder.identifier
        completionHandler(isWeighIn ? [.banner, .list, .sound] : [.sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if response.notification.request.identifier == WeighInReminder.identifier,
            response.actionIdentifier == UNNotificationDefaultActionIdentifier
        {
            Task { @MainActor in OpenedLink.shared.opensWeight = true }
        }
        completionHandler()
    }
}
