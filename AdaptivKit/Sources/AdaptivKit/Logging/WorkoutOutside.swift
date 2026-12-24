import Foundation

// What a running workout should show outside the app: the end-of-rest notification and the Live
// Activity. Plain values made from the log, so that a write with the same result causes no work.

/// The notification at the end of a rest or of a timed cardio step. There is one per session.
public struct WorkoutNotification: Sendable, Equatable {
    public static let restTitle = "Rest over"
    public static let allDone = "All sets done — finish when ready"
    public static let stepTitle = "Step done"
    public static let lastStep = "Last step — finish when ready"
    private static let prefix = "rest."

    public let identifier: String
    public let endsAt: Date
    public let title: String
    public let body: String
    /// The set whose rest this is.
    public let rowKey: UUID?
    /// The step whose end this is, as `SessionLog.currentStepKey` names it.
    public let stepKey: String?

    public init(
        identifier: String, endsAt: Date, title: String, body: String, rowKey: UUID? = nil, stepKey: String? = nil
    ) {
        self.identifier = identifier
        self.endsAt = endsAt
        self.title = title
        self.body = body
        self.rowKey = rowKey
        self.stepKey = stepKey
    }

    public static func identifier(_ sessionId: UUID) -> String { prefix + sessionId.wire }

    /// The session of an identifier made here; nil for any other.
    public static func sessionId(of identifier: String) -> UUID? {
        guard identifier.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(identifier.dropFirst(prefix.count)))
    }

    /// Nil when no rest and no timed step is running. A pause does not stop a step's time.
    public static func desired(_ log: SessionLog, now: Date) -> WorkoutNotification? {
        guard !log.isOver else { return nil }
        if log.cardio != nil {
            guard let alarm = log.stepAlarm, alarm.endsAt > now else { return nil }
            return WorkoutNotification(
                identifier: identifier(log.sessionId), endsAt: alarm.endsAt, title: stepTitle,
                body: alarm.label.isEmpty ? lastStep : "Next: \(alarm.label)", stepKey: log.currentStepKey)
        }
        guard let timer = log.restTimer, !timer.isOver(now: now) else { return nil }
        let next = log.nextSetLabel(after: timer)
        return WorkoutNotification(
            identifier: identifier(log.sessionId), endsAt: timer.endsAt, title: restTitle,
            body: next.isEmpty ? allDone : "Next: \(next)", rowKey: timer.rowKey)
    }
}

/// What to do with the notification after the log changed.
public enum WorkoutNotificationChange: Sendable, Equatable {
    case schedule(WorkoutNotification)
    /// The time ran out: what was or is about to be delivered stays.
    case keep
    /// Skipped, unticked, moved on, finished or discarded: nothing pending and nothing delivered is left.
    case remove

    /// - Parameters:
    ///   - previous: What was last scheduled; nil when not known, such as after a relaunch.
    ///   - log: Nil when the session ended.
    public static func after(
        previous: WorkoutNotification?, log: SessionLog?, now: Date
    ) -> WorkoutNotificationChange {
        guard let log, !log.isOver else { return .remove }
        if let desired = WorkoutNotification.desired(log, now: now) { return .schedule(desired) }
        if log.cardio != nil {
            // "Step done" stays only while its step is the current one.
            guard let alarm = log.stepAlarm, alarm.endsAt <= now else { return .remove }
            guard let previous else { return .keep }
            return previous.stepKey == log.currentStepKey && previous.endsAt <= now ? .keep : .remove
        }
        if let previous {
            let stillLogged =
                previous.rowKey.map { key in
                    log.blocks.contains { block in block.rows.contains { $0.key == key && $0.isLogged } }
                } ?? true
            return previous.endsAt <= now && stillLogged ? .keep : .remove
        }
        return log.restTimer?.isOver(now: now) == true ? .keep : .remove
    }
}

/// What the Live Activity of a workout shows. It is also ActivityKit's content state, so it stays small,
/// and later additions (the current set, the current step) are optional.
public struct WorkoutActivityContent: Sendable, Hashable, Codable {
    public struct Resting: Sendable, Hashable, Codable {
        public var endsAt: Date
        /// Seconds.
        public var total: Int
        /// "Bench Press" or "after round 2".
        public var label: String
        /// Names the timer for the buttons.
        public var timerKey: String

        public init(endsAt: Date, total: Int, label: String, timerKey: String) {
            self.endsAt = endsAt
            self.total = total
            self.label = label
            self.timerKey = timerKey
        }

        /// The range a countdown runs over.
        public var interval: ClosedRange<Date> {
            endsAt.addingTimeInterval(-Double(max(1, total)))...endsAt
        }
    }

    /// The set to do next, which "Log set" logs.
    public struct CurrentSet: Sendable, Hashable, Codable {
        /// "Bench Press", with the number of a repeated exercise.
        public var exercise: String
        public var number: Int
        public var count: Int
        /// What would be logged, "100 kg × 5 · RPE 8"; when the set cannot be logged as it stands, the
        /// plan's target, or nil without one.
        public var values: String?
        public var canLog: Bool
        public var blockId: UUID
        public var rowKey: UUID

        public init(
            exercise: String, number: Int, count: Int, values: String? = nil, canLog: Bool, blockId: UUID,
            rowKey: UUID
        ) {
            self.exercise = exercise
            self.number = number
            self.count = count
            self.values = values
            self.canLog = canLog
            self.blockId = blockId
            self.rowKey = rowKey
        }

        /// "Set 2 of 3".
        public var place: String { "Set \(number) of \(count)" }
    }

    /// The cardio step being done, which "Next" leaves.
    public struct Step: Sendable, Hashable, Codable {
        /// "Run 800 m", "Recover".
        public var name: String
        /// "Step 2 / 8 · round 1/3".
        public var place: String
        /// "zone 3–4 · Power 200–220 W"; nil without a target.
        public var target: String?
        /// When the step was started; nil before.
        public var since: Date?
        /// Of a timed step that was started.
        public var endsAt: Date?
        /// `SessionLog.currentStepKey`, for the button.
        public var key: String
        /// There is a step to start or to go on to.
        public var canMove: Bool
        /// "Recovery · 2:00"; nil on the last step.
        public var next: String?
        /// The time was up when this was made; a stale date in the past cannot be relied on.
        public var isOver: Bool

        public init(
            name: String, place: String, target: String? = nil, since: Date? = nil, endsAt: Date? = nil,
            key: String, canMove: Bool, next: String? = nil, isOver: Bool = false
        ) {
            self.name = name
            self.place = place
            self.target = target
            self.since = since
            self.endsAt = endsAt
            self.key = key
            self.canMove = canMove
            self.next = next
            self.isOver = isOver
        }

        public var isStarted: Bool { since != nil }
    }

    public var title: String
    /// Counting up from here gives the active time, pauses left out.
    public var clockStart: Date
    /// The active time while paused; nil when running.
    public var pausedSeconds: Int?
    public var resting: Resting?
    /// "Bench Press · Set 3 of 4"; nil when the log names none.
    public var next: String?
    /// Sets are logged and none is left.
    public var isDone: Bool
    /// Also while resting: when a rest runs out with the app suspended, this is all the activity has.
    public var current: CurrentSet?
    /// The sport of a cardio workout; nil for strength.
    public var sport: String?
    /// Of a cardio workout with steps; a swim has none.
    public var step: Step?

    public init(
        title: String, clockStart: Date, pausedSeconds: Int? = nil, resting: Resting? = nil, next: String? = nil,
        isDone: Bool = false, current: CurrentSet? = nil, sport: String? = nil, step: Step? = nil
    ) {
        self.title = title
        self.clockStart = clockStart
        self.pausedSeconds = pausedSeconds
        self.resting = resting
        self.next = next
        self.isDone = isDone
        self.current = current
        self.sport = sport
        self.step = step
    }

    /// Nil when the log is not of a running workout: a log left after a finish is not a workout.
    public static func desired(_ log: SessionLog, now: Date) -> WorkoutActivityContent? {
        guard !log.isOver, let info = log.info else { return nil }
        let server = info.events.map { SessionClockEvent(event: $0.event, at: $0.at.date) }
        let local = log.events.map { SessionClockEvent(event: $0.event.rawValue, at: $0.at.date) }
        let events = server + local
        let closed = SessionClock.activeSeconds(events, now: nil)
        let openSince = SessionClock.openSince(events)
        let clockStart = (openSince ?? info.startedAt.date).addingTimeInterval(-Double(closed))
        let pausedSeconds = openSince == nil ? closed : nil
        guard info.isStrength else {
            return WorkoutActivityContent(
                title: LoggerText.title(info), clockStart: clockStart, pausedSeconds: pausedSeconds,
                sport: log.cardio?.sport ?? "other", step: log.activityStep(now: now))
        }
        var resting: Resting?
        if let timer = log.restTimer, !timer.isOver(now: now) {
            resting = Resting(endsAt: timer.endsAt, total: timer.total, label: log.restLabel(timer), timerKey: timer.key)
        }
        let upcoming = log.upcomingSet(after: log.restTimer)
        return WorkoutActivityContent(
            title: LoggerText.title(info),
            clockStart: clockStart, pausedSeconds: pausedSeconds, resting: resting, next: upcoming?.label,
            isDone: upcoming == nil && log.blocks.contains { $0.rows.contains(where: \.isLogged) },
            current: upcoming.map { log.currentSet($0) })
    }
}

extension SessionLog {
    /// The set to do next, from where the athlete is now; "" when nothing is left.
    func nextSetLabel(after timer: RestTimer?) -> String {
        upcomingSet(after: timer)?.label ?? ""
    }

    func upcomingSet(after timer: RestTimer?) -> NextSet.Place? {
        NextSet.upcoming(blocks, justLogged: lastBlockId ?? timer?.blockId, removed: removals) {
            exercise($0.exerciseId)?.name ?? "Exercise"
        }
    }

    /// Nil for a swim, which has no step tracker, and without steps.
    fileprivate func activityStep(now: Date) -> WorkoutActivityContent.Step? {
        guard let cardio, cardio.sport != "swim" else { return nil }
        let intervals = intervals
        let index = currentStepIndex
        guard intervals.indices.contains(index), let key = currentStepKey else { return nil }
        let step = intervals[index]
        let unit = UnitFormat.displayDistanceUnit(sport: cardio.sport, cardio.distanceUnit)
        let targets = step.targets.map { LiveSteps.compactTarget($0, paceUnit: cardio.paceUnit) }
        let endsAt = stepAlarm?.endsAt
        return WorkoutActivityContent.Step(
            name: LiveSteps.title(step, sport: cardio.sport, unit: unit),
            place: LiveSteps.place(intervals, index: index),
            target: targets.isEmpty ? nil : targets.joined(separator: " · "), since: tracker?.since.date,
            endsAt: endsAt, key: key, canMove: canMove(.forward),
            next: StepAlarm.nextLabel(
                intervals, index: index, distanceUnit: cardio.distanceUnit, sport: cardio.sport),
            isOver: endsAt.map { $0 <= now } ?? false)
    }

    fileprivate func currentSet(_ upcoming: NextSet.Place) -> WorkoutActivityContent.CurrentSet {
        let row = upcoming.next.row
        let values = try? SetLogger.validate(row, unit: unit)
        return WorkoutActivityContent.CurrentSet(
            exercise: upcoming.name, number: upcoming.number, count: upcoming.count,
            values: values.map { $0.text(unit: unit) } ?? row.plannedSetId.flatMap { targets[$0] },
            canLog: values != nil, blockId: upcoming.next.block.id, rowKey: row.key)
    }
}
