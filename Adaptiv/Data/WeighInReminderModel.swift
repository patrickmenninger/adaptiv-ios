import AdaptivKit
import Foundation
import Observation
@preconcurrency import UserNotifications

/// The notification centre for the weigh-in reminder. It touches only its own identifier. What a banner
/// and a tap do is in `RestNotificationPresenter`, the app's one delegate.
struct SystemWeighInNotifications: WeighInNotifying {
    func permission() async -> WeighInPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return switch settings.authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
    }

    func requestPermission() async throws {
        _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    func isScheduled() async -> Bool {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
            .contains { $0.identifier == WeighInReminder.identifier }
    }

    func schedule(_ reminder: WeighInReminder) async throws {
        let content = UNMutableNotificationContent()
        content.title = WeighInReminder.title
        content.body = WeighInReminder.body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.components, repeats: true)
        // The same identifier replaces what was there.
        try await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: WeighInReminder.identifier, content: content, trigger: trigger))
    }

    func remove() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [WeighInReminder.identifier])
        center.removeDeliveredNotifications(withIdentifiers: [WeighInReminder.identifier])
    }
}

struct DefaultsWeighInStore: WeighInStore {
    var key = "weighInReminder"

    func read() -> Data? { UserDefaults.standard.data(forKey: key) }

    func write(_ data: Data?) {
        if let data {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}

/// What the reminder's card shows. `WeighInKeeper` does the work.
@MainActor
@Observable
final class WeighInReminderModel {
    /// Nil until first read.
    private(set) var status: WeighInKeeper.Status?
    /// Only the newest call's answer is shown. A time wheel changes many times in a row.
    @ObservationIgnored private var latest = 0

    func refresh(_ keeper: WeighInKeeper) async {
        await show { await keeper.status() }
    }

    func set(_ reminder: WeighInReminder?, keeper: WeighInKeeper) async {
        await show { await keeper.set(reminder) }
    }

    private func show(_ work: @MainActor () async -> WeighInKeeper.Status) async {
        latest += 1
        let request = latest
        let read = await work()
        if request == latest { status = read }
    }
}
