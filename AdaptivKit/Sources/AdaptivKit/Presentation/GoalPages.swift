import Foundation

/// The Goals list: the web app's `goals-client.tsx`.
public struct GoalListPage: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let typeLabel: String
        public let name: String
        /// Nil without a target date.
        public let days: String?
        public let daysUnit: String
        public let meta: String
        public let status: String
        public let statusLabel: String
        public let role: GoalRole
        public let roleLabel: String
    }

    public struct Section: Sendable, Equatable, Identifiable {
        public let title: String
        public let rows: [Row]
        public var id: String { title }
    }

    public static let subtitle = "Targets, events and milestones."
    public static let emptyTitle = "No goals yet"
    public static let emptyHint = "Add a training goal or target event to get started."

    /// Primary, next primary, the other active ones and the paused, without the empty ones.
    public let sections: [Section]
    /// Completed and archived, closed at first.
    public let closed: [Row]

    public var isEmpty: Bool { sections.isEmpty && closed.isEmpty }
    public var closedTitle: String { "Completed & archived (\(closed.count))" }

    public init(_ view: GoalsViewData) {
        let today = view.today
        let active = view.goals.filter { $0.status.value == .active }
        let candidates = active.map { PrimaryCandidate($0) }
        func role(_ goal: GoalsViewData.Goal) -> GoalRole {
            PrimaryRules.role(PrimaryCandidate(goal), in: candidates, today: today)
        }
        func rows(_ goals: [GoalsViewData.Goal]) -> [Row] {
            goals.map { Self.row($0, role: role($0), today: today) }
        }
        let groups: [(String, [GoalsViewData.Goal])] = [
            ("Primary", active.filter { role($0) == .primary }),
            ("Next primary", active.filter { role($0) == .nextPrimary }),
            ("Active", active.filter { role($0) == .secondary }),
            ("Paused", view.goals.filter { $0.status.value == .paused }),
            // A status from a newer server is shown rather than dropped.
            ("Other", view.goals.filter { $0.status.value == nil }),
        ]
        sections = groups.filter { !$0.1.isEmpty }.map { Section(title: $0.0, rows: rows($0.1)) }
        closed = view.goals.filter { $0.status.value == .completed || $0.status.value == .archived }
            .map { Self.row($0, role: .secondary, today: today) }
    }

    private static func row(_ goal: GoalsViewData.Goal, role: GoalRole, today: CalendarDate) -> Row {
        let progress = GoalStatusRules.progress(
            targetDate: goal.targetDate, milestones: goal.milestones.map(\.date), today: today)
        var parts: [String] = []
        if let start = goal.startDate, !PrimaryRules.hasStarted(start, today: today) {
            parts.append("Starts \(GoalText.date(start))")
        }
        parts.append(
            goal.targetDate.map(GoalText.date) ?? GoalStatusRules.describeDaysToTarget(progress.daysToTarget))
        if progress.total > 0 { parts.append("\(progress.past)/\(progress.total) milestones passed") }
        return Row(
            id: goal.id, typeLabel: HomeText.goalTypeLabel(goal.goalType.rawValue), name: goal.name,
            days: progress.daysToTarget.map { "\(abs($0))" },
            daysUnit: (progress.daysToTarget ?? 0) >= 0 ? "days to go" : "days ago",
            meta: parts.joined(separator: " · "), status: goal.status.rawValue,
            statusLabel: GoalText.capitalized(goal.status.rawValue), role: role,
            roleLabel: GoalText.capitalized(role.rawValue))
    }
}

/// One goal's page: the web app's `goals/[id]` without its plan.
public struct GoalPage: Sendable, Equatable {
    public struct Action: Sendable, Equatable, Identifiable {
        public let status: GoalStatus
        public let label: String
        public var id: String { status.rawValue }
    }

    public struct Milestone: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let name: String
        /// "Fri, Jan 8, 2027 • Milestone".
        public let detail: String
        public let notes: String?
        /// False for a kind this build cannot send back.
        public let canEdit: Bool
    }

    public let typeLabel: String
    /// Nil for a secondary goal.
    public let roleLabel: String?
    public let status: String
    public let statusLabel: String
    public let name: String
    public let startDate: String?
    public let targetDate: String
    public let days: String?
    public let daysUnit: String
    public let milestonesPast: Int
    public let milestonesTotal: Int
    /// The targets in the user's units.
    public let targetLines: [String]
    public let notes: String?
    /// Status changes other than archiving.
    public let actions: [Action]
    public let canArchive: Bool
    public let isArchived: Bool
    public let canMakePrimary: Bool
    /// Asked about before the goal is made primary.
    public let primaryWarning: String?
    public let canEdit: Bool
    public let milestones: [Milestone]

    public static let noMilestones = "No milestones yet."
    public static let archivedText = "Archived goals cannot be changed."
    public static let archiveLabel = "Confirm archive (cannot be undone)"
    public static let madePrimaryNow = "This is now your primary goal."

    public var passedText: String? {
        milestonesTotal > 0 ? "\(milestonesPast)/\(milestonesTotal) passed" : nil
    }

    public static func statusChanged(_ status: String) -> String { "Goal is now \(status)." }

    public static func madePrimary(startsLater: CalendarDate?) -> String {
        startsLater.map { "This becomes your primary goal on \(GoalText.date($0))." } ?? madePrimaryNow
    }

    public init(_ view: GoalViewData) {
        let goal = view.goal
        let status = goal.status.value
        let role = view.role.value
        typeLabel = HomeText.goalTypeLabel(goal.goalType.rawValue)
        roleLabel = role == .primary ? "Primary" : role == .nextPrimary ? "Next primary" : nil
        self.status = goal.status.rawValue
        statusLabel = GoalText.capitalized(goal.status.rawValue)
        name = goal.name
        startDate = goal.startDate.map(GoalText.date)
        targetDate = goal.targetDate.map(GoalText.date) ?? "Not set"
        let remaining = view.progress.daysToTarget
        days = remaining.map { "\(abs($0))" }
        if let remaining {
            daysUnit =
                remaining >= 0 ? "day\(remaining == 1 ? "" : "s") to go" : "day\(remaining == -1 ? "" : "s") ago"
        } else {
            daysUnit = ""
        }
        milestonesPast = view.progress.milestonesPast
        milestonesTotal = view.progress.milestonesTotal
        targetLines = GoalText.metricLines(goal.targetMetrics, weight: view.units.weight, distance: view.units.distance)
        notes = goal.notes.flatMap { $0.isEmpty ? nil : $0 }
        let next = status.map { GoalStatusRules.transitions(from: $0) } ?? []
        actions = next.filter { $0 != .archived }.map { to in
            let label =
                switch to {
                case .active: status == .completed ? "Reopen" : "Resume"
                case .paused: "Pause"
                case .completed: "Complete"
                case .archived: "Archive"
                }
            return Action(status: to, label: label)
        }
        canArchive = next.contains(.archived)
        isArchived = status == .archived
        canMakePrimary = status == .active && role == .secondary
        primaryWarning = view.primaryWithPlan.map {
            "\($0.name) has an active plan. Its weekly reviews stop while this goal is primary."
        }
        canEdit =
            status != nil && status != .archived
            && GoalForm(goal, weightUnit: view.units.weight, distanceUnit: view.units.distance) != nil
        milestones = goal.milestones.map { milestone in
            var parts = [GoalText.date(milestone.date), GoalText.capitalized(milestone.kind.rawValue)]
            if GoalStatusRules.isAfterGoal(milestone.date, targetDate: goal.targetDate) {
                parts.append("After the goal date")
            }
            return Milestone(
                id: milestone.id, name: milestone.name, detail: parts.joined(separator: " • "),
                notes: milestone.notes.flatMap { $0.isEmpty ? nil : $0 }, canEdit: milestone.kind.value != nil)
        }
    }
}
