import Foundation

// Ports of the PWA's `domain/goals`: primary goals over time, status, progress and target lines.

/// What the primary rules need of a goal. Priority and status keep their text.
public struct PrimaryCandidate: Sendable, Equatable {
    public var id: UUID?
    public var name: String
    public var priority: String
    public var status: String
    /// Nil: already started.
    public var startDate: CalendarDate?
    /// Nil: ongoing.
    public var targetDate: CalendarDate?

    public init(
        id: UUID? = nil, name: String = "", priority: String = "primary", status: String = "active",
        startDate: CalendarDate? = nil, targetDate: CalendarDate? = nil
    ) {
        self.id = id
        self.name = name
        self.priority = priority
        self.status = status
        self.startDate = startDate
        self.targetDate = targetDate
    }

    public init(_ goal: GoalsViewData.Goal) {
        self.init(
            id: goal.id, name: goal.name, priority: goal.priority.rawValue, status: goal.status.rawValue,
            startDate: goal.startDate, targetDate: goal.targetDate)
    }

    public init(_ goal: GoalViewData.PrimaryGoal) {
        self.init(
            id: goal.id, name: goal.name, priority: goal.priority.rawValue, status: goal.status.rawValue,
            startDate: goal.startDate, targetDate: goal.targetDate)
    }

    var isActivePrimary: Bool { priority == "primary" && status == "active" }
}

/// `domain/goals/primary.ts`: a goal's range is its start to its target date, both included, and the
/// ranges of the active primary goals never overlap.
public enum PrimaryRules {
    public enum Check: Sendable, Equatable {
        /// `replaces`: the current primary goal that this one takes over from now.
        case allowed(replaces: PrimaryCandidate?)
        case refused(field: GoalFormField, message: String)
    }

    /// No start date counts as started.
    public static func hasStarted(_ start: CalendarDate?, today: CalendarDate) -> Bool {
        start.map { $0 <= today } ?? true
    }

    private static func startsLater(_ a: CalendarDate?, than b: CalendarDate?) -> Bool {
        guard let a else { return false }
        return b.map { a > $0 } ?? true
    }

    /// The active primary goal that started last.
    public static func current(_ goals: [PrimaryCandidate], today: CalendarDate) -> PrimaryCandidate? {
        var best: PrimaryCandidate?
        for goal in goals where goal.isActivePrimary && hasStarted(goal.startDate, today: today) {
            if let found = best, !startsLater(goal.startDate, than: found.startDate) { continue }
            best = goal
        }
        return best
    }

    /// A primary goal that a later one has taken over from counts as secondary.
    public static func role(_ goal: PrimaryCandidate, in goals: [PrimaryCandidate], today: CalendarDate) -> GoalRole {
        guard goal.isActivePrimary else { return .secondary }
        guard hasStarted(goal.startDate, today: today) else { return .nextPrimary }
        return current(goals, today: today)?.id == goal.id ? .primary : .secondary
    }

    private static func overlaps(_ aStart: CalendarDate?, _ aEnd: CalendarDate?, _ other: PrimaryCandidate) -> Bool {
        func notAfter(_ start: CalendarDate?, _ end: CalendarDate?) -> Bool {
            guard let start, let end else { return true }
            return start <= end
        }
        return notAfter(aStart, other.targetDate) && notAfter(other.startDate, aEnd)
    }

    /// Whether a goal with this range can be primary next to the others, and which one it would replace.
    public static func check(
        id: UUID?, alreadyPrimary: Bool, startDate: CalendarDate?, targetDate: CalendarDate?,
        primaries: [PrimaryCandidate], today: CalendarDate
    ) -> Check {
        let others = primaries.filter { $0.isActivePrimary && (id == nil || $0.id != id) }
        let replacing = !alreadyPrimary && hasStarted(startDate, today: today)
        let staying = replacing ? others.filter { !hasStarted($0.startDate, today: today) } : others
        let clash = staying.filter { overlaps(startDate, targetDate, $0) }
            .min { startsLater($1.startDate, than: $0.startDate) }
        guard let clash else { return .allowed(replaces: replacing ? current(others, today: today) : nil) }
        if let from = clash.startDate, startDate.map({ $0 < from }) ?? true {
            return .refused(
                field: .targetDate,
                message: "\(clash.name) is your primary goal from \(GoalText.date(from)). "
                    + "Choose a target date before then.")
        }
        guard let until = clash.targetDate else {
            return .refused(
                field: .startDate,
                message: "\(clash.name) is primary and has no target date, so it is still ongoing. "
                    + "Give it a target date first.")
        }
        return .refused(
            field: .startDate,
            message: "\(clash.name) is your primary goal until \(GoalText.date(until)). "
                + "Choose a start date after that.")
    }
}

/// `domain/goals/status.ts`.
public enum GoalStatusRules {
    public static func transitions(from status: GoalStatus) -> [GoalStatus] {
        switch status {
        case .active: [.paused, .completed, .archived]
        case .paused: [.active, .completed, .archived]
        case .completed: [.archived, .active]
        case .archived: []
        }
    }

    /// Same to same is a no-op.
    public static func canTransition(_ from: GoalStatus, to: GoalStatus) -> Bool {
        from == to || transitions(from: from).contains(to)
    }

    /// A goal without a target date accepts any date.
    public static func isAfterGoal(_ milestone: CalendarDate, targetDate: CalendarDate?) -> Bool {
        targetDate.map { milestone > $0 } ?? false
    }

    /// A milestone after the target date is not counted, and one dated today is not yet past.
    public static func progress(
        targetDate: CalendarDate?, milestones: [CalendarDate], today: CalendarDate
    ) -> (daysToTarget: Int?, total: Int, past: Int) {
        let counted = milestones.filter { !isAfterGoal($0, targetDate: targetDate) }
        return (
            targetDate.map { HomeText.daysUntil(today, $0) }, counted.count,
            counted.filter { $0 < today }.count)
    }

    public static func describeDaysToTarget(_ days: Int?) -> String {
        guard let days else { return "No target date" }
        if days == 0 { return "today" }
        let count = abs(days)
        let unit = count == 1 ? "day" : "days"
        return days > 0 ? "in \(count) \(unit)" : "\(count) \(unit) ago"
    }
}

/// Words and numbers of the goal pages (`domain/goals/schema.ts`).
public enum GoalText {
    /// "Wed, Oct 28, 2026".
    public static func date(_ date: CalendarDate) -> String {
        DateText.formatShortDate(date.description)
    }

    /// The first letter in upper case.
    public static func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    /// "h:mm:ss" or "mm:ss" (minutes unbounded) to seconds; nil if invalid.
    public static func parseDuration(_ text: String) -> Int? {
        let parts = jsTrim(text).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3,
            parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { $0 >= 48 && $0 <= 57 } }),
            parts.dropFirst().allSatisfy({ $0.utf8.count <= 2 }),
            // Far past every limit, and small enough to multiply.
            let first = Int(parts[0]), first <= 1_000_000_000, let second = Int(parts[1])
        else { return nil }
        if parts.count == 2 { return second > 59 ? nil : first * 60 + second }
        guard let third = Int(parts[2]), second <= 59, third <= 59 else { return nil }
        return first * 3600 + second * 60 + third
    }

    /// Always "h:mm:ss".
    public static func formatDuration(_ seconds: Int) -> String {
        "\(seconds / 3600):\(DurationText.pad2(String(seconds % 3600 / 60))):\(DurationText.pad2(String(seconds % 60)))"
    }

    /// The stored targets as lines; what is not stored is left out.
    public static func metricLines(
        _ metrics: GoalViewData.TargetMetrics, weight: WeightUnit, distance: DistanceUnit
    ) -> [String] {
        var lines: [String] = []
        if let race = metrics.distance { lines.append("Distance: \(race.rawValue)") }
        if let km = metrics.distanceKm {
            lines.append("Distance: \(UnitFormat.formatGoalDistance(km, distance))")
        }
        if let time = metrics.targetFinishTimeS { lines.append("Target finish time: \(formatDuration(time))") }
        for lift in metrics.lifts ?? [] {
            lines.append("\(lift.exerciseName): \(UnitFormat.formatWeight(lift.weightKg, weight)) × \(lift.reps)")
        }
        return lines
    }
}
