import AdaptivKit
import Foundation
import Observation
import UIKit
import UserNotifications
import os

/// Keeps the notification at the end of a rest or step and the Live Activity in step with the logs, and is the
/// only place that touches either.
///
/// Order: every change is one job in a chain, run one after another, and a job reads the stored log
/// when it runs, not when it was asked for. A slow older job can therefore never put an older state
/// over a newer one.
///
/// An activity starts while the app is in the foreground, for a log that changes or whose screen is open, or
/// that the server names as running; only once per workout, so that one the athlete swiped away stays away.
/// It ends when the log ends (finish, discard) or the server says that the session is not the running one.
@MainActor
@Observable
final class WorkoutCoordinator {
    /// Why there will be no alert at the end of a rest or step, to be said beside its countdown.
    private(set) var alertNote: String?

    @ObservationIgnored private let logs: SessionLogStore
    @ObservationIgnored private let notifications: any RestNotifying
    @ObservationIgnored private let activities: any WorkoutActivityHosting
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var scheduled: [UUID: WorkoutNotification] = [:]
    /// Sessions with nothing to remove, so that a write does not remove again.
    @ObservationIgnored private var cleared: Set<UUID> = []
    /// Sessions whose rest or step ran out: the delivered notification stays.
    @ObservationIgnored private var ranOut: Set<UUID> = []
    @ObservationIgnored private var shown: [UUID: WorkoutActivityContent] = [:]
    @ObservationIgnored private var waits: [UUID: (endsAt: Date, task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var hasAsked = false
    @ObservationIgnored private var presses = ActivityPresses()
    @ObservationIgnored private let logger = Logger(subsystem: "Adaptiv", category: "workout-outside")

    private static let denied = "No alert: notifications are off"
    private static let failed = "No alert set"

    init(logs: SessionLogStore, notifications: any RestNotifying, activities: any WorkoutActivityHosting) {
        self.logs = logs
        self.notifications = notifications
        self.activities = activities
        logs.addObserver { sessionId, _ in
            Task { @MainActor in await self.sync(sessionId) }
        }
    }

    /// The coordinator of this launch, with the Live Activity's buttons wired to it. To be called before
    /// any scene, since a button may launch the app in the background.
    static func launch(logs: SessionLogStore) -> WorkoutCoordinator {
        let coordinator = make(logs: logs)
        RestIntentHandler.perform = { action, sessionId, timerKey in
            Usage.count(action == .skip ? .liveRestSkip : .liveRestAdd)
            await coordinator.rest(action, sessionId: sessionId, timerKey: timerKey)
        }
        LogSetIntentHandler.perform = { sessionId, blockId, rowKey in
            Usage.count(.liveLogSet)
            await coordinator.logSet(sessionId: sessionId, blockId: blockId, rowKey: rowKey)
        }
        NextStepIntentHandler.perform = { sessionId, stepKey in
            Usage.count(.liveNextStep)
            await coordinator.nextStep(sessionId: sessionId, stepKey: stepKey)
        }
        return coordinator
    }

    private static func make(logs: SessionLogStore) -> WorkoutCoordinator {
        #if DEBUG
        // UI tests record instead, so that no system alert appears.
        if UITestMode.scenario != nil {
            return WorkoutCoordinator(
                logs: logs, notifications: UITestNotifications(), activities: UITestActivities())
        }
        #endif
        UNUserNotificationCenter.current().delegate = RestNotificationPresenter.shared
        return WorkoutCoordinator(
            logs: logs, notifications: SystemRestNotifications(), activities: SystemWorkoutActivities())
    }

    // MARK: - What the app tells it

    /// Brings what is outside in line with the stored log. Returns when it is.
    func sync(_ sessionId: UUID) async {
        await enqueue { await self.apply(sessionId) }
    }

    /// A button of the Live Activity. The notification and the activity are up to date on return.
    func rest(_ action: RestAction, sessionId: UUID, timerKey: String) async {
        var isAccepted = false
        do {
            isAccepted = try logs.applyRest(action, sessionId: sessionId, timerKey: timerKey, now: Date())
        } catch {
            logger.error("Changing a rest failed: \(String(describing: type(of: error)), privacy: .public)")
        }
        // Drawn again even when nothing changed: the button may be on an old picture.
        await redraw(sessionId, isAccepted: isAccepted)
    }

    /// "Log set" of the Live Activity. Ignored right after another press, so that a double tap logs one set.
    func logSet(sessionId: UUID, blockId: UUID, rowKey: UUID) async {
        let now = Date()
        var isAccepted = false
        if presses.allows(sessionId, now: now) {
            do {
                isAccepted = try logs.logShownSet(sessionId: sessionId, blockId: blockId, rowKey: rowKey, now: now)
            } catch {
                logger.error("Logging a set failed: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        // Drawn again in every case: the button may be on an old picture.
        await redraw(sessionId, isAccepted: isAccepted)
    }

    /// "Start step" or "Next" of the Live Activity. Ignored right after another press, since the next step's
    /// button appears under the finger.
    func nextStep(sessionId: UUID, stepKey: String) async {
        let now = Date()
        var isAccepted = false
        if presses.allows(sessionId, now: now) {
            do {
                isAccepted = try logs.moveShownStep(sessionId: sessionId, stepKey: stepKey, now: now)
            } catch {
                logger.error("Moving a step failed: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        await redraw(sessionId, isAccepted: isAccepted)
    }

    private func redraw(_ sessionId: UUID, isAccepted: Bool) async {
        if isAccepted { presses.accepted(sessionId, now: Date()) }
        shown[sessionId] = nil
        await sync(sessionId)
        // Again, since the next button is only now under the finger.
        if isAccepted { presses.accepted(sessionId, now: Date()) }
    }

    /// At app start and on return to the foreground.
    func reconcile() async {
        if await notifications.permission() == .allowed, alertNote == Self.denied { alertNote = nil }
        for sessionId in await sessionsOutside() {
            await sync(sessionId)
        }
    }

    /// The server's answer to which workout is running; nil: none. What belongs to another one goes.
    func serverRunning(_ running: UUID?) async {
        for sessionId in await sessionsOutside() where sessionId != running {
            await enqueue { await self.drop(sessionId) }
        }
        if let running { await sync(running) }
    }

    // MARK: - The chain

    private func enqueue(_ job: @escaping @MainActor () async -> Void) async {
        let previous = queue
        let task = Task { @MainActor in
            await previous?.value
            await job()
        }
        queue = task
        await task.value
    }

    private func sessionsOutside() async -> Set<UUID> {
        let identifiers = await notifications.identifiers()
        var sessions = Set(activities.sessions())
        sessions.formUnion(identifiers.compactMap(WorkoutNotification.sessionId(of:)))
        sessions.formUnion(scheduled.keys)
        // A running rest or step may have no alert yet, such as when notifications were just turned on.
        sessions.formUnion(waits.keys)
        return sessions
    }

    private func apply(_ sessionId: UUID) async {
        let log: SessionLog?
        do {
            if case .log(let found) = try logs.read(sessionId) { log = found } else { log = nil }
        } catch {
            // Such as before the first unlock. What is outside is left as it is.
            logger.error("Reading a log failed: \(String(describing: type(of: error)), privacy: .public)")
            return
        }
        let now = Date()
        if let log { expire(log, now: now) }
        await applyNotification(sessionId, log, now: now)
        await applyActivity(sessionId, log, now: now)
        watchEnd(sessionId, log, now: now)
    }

    private func drop(_ sessionId: UUID) async {
        waits.removeValue(forKey: sessionId)?.task.cancel()
        scheduled[sessionId] = nil
        ranOut.remove(sessionId)
        cleared.insert(sessionId)
        shown[sessionId] = nil
        await notifications.remove(WorkoutNotification.identifier(sessionId))
        await activities.end(sessionId)
    }

    // MARK: - The rest

    /// Clears a rest that has run out, with a haptic if it did so just now with the app in front.
    private func expire(_ log: SessionLog, now: Date) {
        guard let timer = log.restTimer, timer.isOver(now: now) else { return }
        if UIApplication.shared.applicationState == .active,
            TimerEnd.shouldSignal(endsAt: timer.endsAt, now: now, alreadyPlayed: false)
        {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        do {
            try logs.update(log.sessionId, now: now) { _ = $0.clearEndedRest(now: now) }
        } catch {
            logger.error("Clearing a rest failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    /// Wakes at the end of the running rest or timed step, as long as the app is running: the activity then
    /// says so. The haptic of a step is the cardio screen's.
    private func watchEnd(_ sessionId: UUID, _ log: SessionLog?, now: Date) {
        let end = log.flatMap { WorkoutNotification.desired($0, now: now)?.endsAt }
        if waits[sessionId]?.endsAt == end { return }
        waits.removeValue(forKey: sessionId)?.task.cancel()
        guard let end else { return }
        let task = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow) + 0.05))
            } catch {
                // Cancelled: the rest or step was moved or stopped.
                return
            }
            await self.sync(sessionId)
        }
        waits[sessionId] = (endsAt: end, task: task)
    }

    private func applyNotification(_ sessionId: UUID, _ log: SessionLog?, now: Date) async {
        let change = WorkoutNotificationChange.after(previous: scheduled[sessionId], log: log, now: now)
        switch change {
        case .schedule(let notification):
            guard scheduled[sessionId] != notification else { return }
            await schedule(notification, sessionId: sessionId)
        case .keep:
            ranOut.insert(sessionId)
        case .remove:
            // After the end of a rest that this launch did not schedule, the delivered one stays too. Not so
            // for a step, whose log still says which one has ended.
            let isDelivered =
                ranOut.contains(sessionId) && scheduled[sessionId] == nil && log?.isOver == false && log?.cardio == nil
            guard !isDelivered, !cleared.contains(sessionId) else { return }
            scheduled[sessionId] = nil
            ranOut.remove(sessionId)
            cleared.insert(sessionId)
            await notifications.remove(WorkoutNotification.identifier(sessionId))
        }
    }

    private func schedule(_ notification: WorkoutNotification, sessionId: UUID) async {
        switch await notifications.permission() {
        case .allowed:
            do {
                try await notifications.schedule(notification)
                scheduled[sessionId] = notification
                cleared.remove(sessionId)
                ranOut.remove(sessionId)
                alertNote = nil
            } catch {
                logger.error("Scheduling an alert failed: \(String(describing: error), privacy: .public)")
                alertNote = Self.failed
            }
        case .denied:
            alertNote = Self.denied
        case .notAsked:
            ask(sessionId)
        }
    }

    /// Asked at the first rest or timed step, once. Outside the chain, so that the question does not hold up
    /// the activity.
    private func ask(_ sessionId: UUID) {
        guard !hasAsked, UIApplication.shared.applicationState == .active else { return }
        hasAsked = true
        Task { @MainActor in
            await notifications.requestPermission()
            await sync(sessionId)
        }
    }

    // MARK: - The activity

    private func applyActivity(_ sessionId: UUID, _ log: SessionLog?, now: Date) async {
        let isShowing = activities.sessions().contains(sessionId)
        guard let log, let content = WorkoutActivityContent.desired(log, now: now) else {
            shown[sessionId] = nil
            if isShowing { await activities.end(sessionId) }
            return
        }
        if isShowing {
            if shown[sessionId] != content {
                await activities.update(sessionId, content)
                shown[sessionId] = content
            }
        } else if !log.hasStartedActivity, activities.areEnabled,
            UIApplication.shared.applicationState != .background
        {
            do {
                try activities.start(sessionId, content)
                shown[sessionId] = content
            } catch {
                // Logging goes on without it.
                logger.error("Starting an activity failed: \(String(describing: error), privacy: .public)")
                return
            }
        } else {
            return
        }
        if !log.hasStartedActivity { noteStarted(sessionId, now: now) }
    }

    private func noteStarted(_ sessionId: UUID, now: Date) {
        do {
            try logs.update(sessionId, now: now) { $0.hasStartedActivity = true }
        } catch {
            logger.error("Noting an activity failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}
