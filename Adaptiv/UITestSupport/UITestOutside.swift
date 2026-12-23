#if DEBUG
import AdaptivKit
import Foundation
import os

/// In UI-test mode the notification centre and ActivityKit are not used: what would have been done is
/// recorded for the test, and no system alert appears.
final class UITestNotifications: RestNotifying {
    private struct State {
        var permission: RestPermission
        var scheduled: Set<String> = []
    }

    private let state = OSAllocatedUnfairLock(
        initialState: State(permission: UITestMode.alertsAreRefused ? .denied : .notAsked))

    func permission() async -> RestPermission {
        state.withLock { $0.permission }
    }

    func requestPermission() async {
        UITestMode.record(UITestSignal(kind: "ask", id: ""))
        state.withLock { $0.permission = .allowed }
    }

    func schedule(_ notification: RestNotification) async throws {
        state.withLock { _ = $0.scheduled.insert(notification.identifier) }
        UITestMode.record(
            UITestSignal(
                kind: "schedule", id: notification.identifier, endsAt: notification.endsAt.timeIntervalSince1970,
                body: notification.body))
    }

    func remove(_ identifier: String) async {
        state.withLock { _ = $0.scheduled.remove(identifier) }
        UITestMode.record(UITestSignal(kind: "remove", id: identifier))
    }

    func identifiers() async -> [String] {
        state.withLock { Array($0.scheduled) }
    }
}

final class UITestActivities: WorkoutActivityHosting {
    private let running = OSAllocatedUnfairLock(initialState: Set<UUID>())

    var areEnabled: Bool { true }

    func sessions() -> [UUID] {
        running.withLock { Array($0) }
    }

    func start(_ sessionId: UUID, _ content: WorkoutActivityContent) throws {
        running.withLock { _ = $0.insert(sessionId) }
        record("start", sessionId, content)
    }

    func update(_ sessionId: UUID, _ content: WorkoutActivityContent) async {
        record("update", sessionId, content)
    }

    func end(_ sessionId: UUID) async {
        let wasRunning = running.withLock { $0.remove(sessionId) != nil }
        if wasRunning { record("end", sessionId, nil) }
    }

    private func record(_ kind: String, _ sessionId: UUID, _ content: WorkoutActivityContent?) {
        UITestMode.record(
            UITestSignal(
                kind: kind, id: sessionId.uuidString.lowercased(),
                endsAt: content?.resting?.endsAt.timeIntervalSince1970, body: content?.next))
    }
}
#endif
