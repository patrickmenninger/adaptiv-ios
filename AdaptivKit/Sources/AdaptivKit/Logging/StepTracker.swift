import Foundation

// Ports of `tracker-edit.ts`, `step-alarm.ts` and `timer-end.ts` (`domain/sessions`).

/// The step being done: its place, when it began and its interval key.
public struct StepTracker: Sendable, Equatable, Codable {
    public var index: Int
    public var since: Instant
    public var key: String?

    public init(index: Int, since: Instant, key: String? = nil) {
        self.index = index
        self.since = since
        self.key = key
    }

    /// The tracker's place in `intervals`: by key when it has one and the index no longer names it, else
    /// the index, kept inside the list.
    public static func index(_ tracker: StepTracker?, in intervals: [Interval]) -> Int {
        guard let tracker else { return 0 }
        let at = max(0, min(tracker.index, intervals.count - 1))
        if let key = tracker.key, !(intervals.indices.contains(at) && intervals[at].key == key),
            let found = intervals.firstIndex(where: { $0.key == key })
        {
            return found
        }
        return at
    }

    private static func signature(_ intervals: [Interval], _ index: Int) -> [String] {
        guard intervals.indices.contains(index) else { return [] }
        let step = intervals[index]
        return [
            step.key, step.stepType, step.durationS.map(String.init) ?? "-",
            step.distanceM.map { "\($0)" } ?? "-", step.movement ?? "-",
        ]
    }

    /// The tracker after the steps were edited. The current step is kept by key with its start; if it is
    /// gone, the one in its place starts now. `rearm`: the alarm has to be set again.
    public static func afterEdit(
        _ old: StepTracker?, from oldIntervals: [Interval], to newIntervals: [Interval], now: Date
    ) -> (tracker: StepTracker?, rearm: Bool) {
        guard let old else { return (nil, false) }
        let oldIndex = index(old, in: oldIntervals)
        let current = oldIntervals.indices.contains(oldIndex) ? oldIntervals[oldIndex] : nil
        let mapped = SessionSteps.remapCurrent(oldIntervals, newIntervals, currentIndex: oldIndex)
        if let current, newIntervals.indices.contains(mapped), newIntervals[mapped].key == current.key {
            let rearm =
                newIntervals[mapped].durationS != current.durationS
                || signature(newIntervals, mapped + 1) != signature(oldIntervals, oldIndex + 1)
            return (StepTracker(index: mapped, since: old.since, key: current.key), rearm)
        }
        let at = min(mapped, max(0, newIntervals.count - 1))
        let key = newIntervals.indices.contains(at) ? newIntervals[at].key : nil
        return (StepTracker(index: at, since: Instant(logging: now), key: key), true)
    }
}

/// What the alarm of a timed step needs; nothing is scheduled here.
public struct StepAlarm: Sendable, Equatable {
    public let endsAt: Date
    /// The next step's type, distance and duration; "" on the last step.
    public let label: String

    private static let labelLimit = 200

    /// Nil when the step has no time.
    public static func forStep(
        _ intervals: [Interval], index: Int, since: Date, distanceUnit: DistanceUnit, sport: String? = nil
    ) -> StepAlarm? {
        guard intervals.indices.contains(index), let duration = intervals[index].durationS, duration > 0
        else { return nil }
        let label = nextLabel(intervals, index: index, distanceUnit: distanceUnit, sport: sport) ?? ""
        return StepAlarm(endsAt: since.addingTimeInterval(Double(duration)), label: label)
    }

    /// The type, distance and duration of the step after this one, timed or not; nil on the last step.
    public static func nextLabel(
        _ intervals: [Interval], index: Int, distanceUnit: DistanceUnit, sport: String? = nil
    ) -> String? {
        guard intervals.indices.contains(index + 1) else { return nil }
        let next = intervals[index + 1]
        let label = [
            LiveSteps.name(next),
            next.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport, distanceUnit) },
            next.durationS.map { DurationText.format(seconds: Double($0)) },
        ].compactMap { $0 }.joined(separator: " · ")
        return jsTrim(String(label.prefix(labelLimit)))
    }
}

public enum TimerEnd {
    /// A signal more than this late is skipped, such as after the app was in the background.
    public static let lateLimit: TimeInterval = 2

    public static func shouldSignal(endsAt: Date, now: Date, alreadyPlayed: Bool) -> Bool {
        let late = now.timeIntervalSince(endsAt)
        return !alreadyPlayed && late >= 0 && late <= lateLimit
    }
}

/// The pool lengths counted in a swim.
public struct SwimCounter: Sendable, Equatable, Codable {
    public enum Pool: String, Sendable, Codable, CaseIterable, Identifiable {
        case m25 = "25m"
        case m50 = "50m"
        case yd25 = "25yd"

        public var id: String { rawValue }
        public var label: String {
            switch self {
            case .m25: "25 m"
            case .m50: "50 m"
            case .yd25: "25 yd"
            }
        }
        public var metres: Double {
            switch self {
            case .m25: 25
            case .m50: 50
            case .yd25: 22.86
            }
        }
    }

    public var pool: Pool
    public var lengths: Int

    public init(pool: Pool = .m25, lengths: Int = 0) {
        self.pool = pool
        self.lengths = lengths
    }

    /// Metres, to 0.1.
    public var metres: Double { JSNumber.round(Double(lengths) * pool.metres, places: 1) }
    public var laps: Int { lengths / 2 }
}
