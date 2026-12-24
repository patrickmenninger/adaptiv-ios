import Foundation

/// A change made on a goal's page. A write is never sent again by itself: after a lost answer the
/// goal is read again, and this says what came of it.
public enum GoalWrite: Sendable, Equatable {
    case status(GoalStatus)
    case makePrimary
    /// `existing`: the milestones there were before.
    case createMilestone(MilestoneBody, existing: Set<UUID>)
    case updateMilestone(UUID, MilestoneBody)
    case deleteMilestone(UUID)

    public func tookEffect(in view: GoalViewData) -> Bool {
        switch self {
        case .status(let status):
            view.goal.status.value == status
        case .makePrimary:
            view.goal.priority.value == .primary
        case .createMilestone(let body, let existing):
            view.goal.milestones.contains { !existing.contains($0.id) && Self.matches($0, body) }
        case .updateMilestone(let id, let body):
            view.goal.milestones.contains { $0.id == id && Self.matches($0, body) }
        case .deleteMilestone(let id):
            !view.goal.milestones.contains { $0.id == id }
        }
    }

    /// For a lost answer whose change does not show.
    public var unsure: String {
        switch self {
        case .status: "The goal status may have been changed. Check the goal before trying again."
        case .makePrimary: "The goal may have been made primary. Check the goal before trying again."
        case .createMilestone, .updateMilestone:
            "The milestone may have been saved. Check the milestones before trying again."
        case .deleteMilestone: "The milestone may have been deleted. Check the milestones before trying again."
        }
    }

    private static func matches(_ milestone: GoalViewData.Milestone, _ body: MilestoneBody) -> Bool {
        milestone.name == body.name && milestone.date == body.date && milestone.kind.value == body.kind
            && milestone.notes == body.notes
    }
}

/// The same for saving the goal form.
public enum GoalSaves {
    public static let createUnsure = "The goal may have been saved. Check your goals before trying again."
    public static let updateUnsure = "The changes may have been saved. Check the goal before trying again."
    public static let updateNotSaved = "The changes were not saved. You can try again."
    public static let updateOutdated =
        "This goal was changed in another tab or device. Reload to see the latest, then make your change again."

    public enum UpdateResult: Sendable, Equatable {
        case saved
        /// Nothing changed there: saving again is safe.
        case notSaved
        /// It changed, but not to this.
        case outdated
    }

    /// - Parameter loadedAt: `updatedAt` of the version that was edited.
    public static func update(_ sent: GoalBody, loadedAt: String, stored: GoalViewData.Goal) -> UpdateResult {
        if holds(stored, sent) { return .saved }
        return stored.updatedAt == loadedAt ? .notSaved : .outdated
    }

    /// The goal a lost create made: one that was not there before and holds what was sent.
    /// - Parameter existing: The goals there were before.
    public static func created(_ sent: GoalBody, existing: Set<UUID>, in view: GoalsViewData) -> UUID? {
        view.goals.first { goal in
            !existing.contains(goal.id) && goal.name == sent.name && goal.goalType.value == sent.target.goalType
                && goal.priority.value == sent.priority && goal.startDate == sent.startDate
                && goal.targetDate == sent.targetDate
        }?.id
    }

    private static func holds(_ goal: GoalViewData.Goal, _ sent: GoalBody) -> Bool {
        goal.name == sent.name && goal.priority.value == sent.priority && goal.startDate == sent.startDate
            && goal.targetDate == sent.targetDate && goal.notes == sent.notes
            && goal.goalType.value == sent.target.goalType && holds(goal.targetMetrics, sent.target)
    }

    private static func holds(_ stored: GoalViewData.TargetMetrics, _ sent: GoalTarget) -> Bool {
        var time: Int?
        var race: RaceDistance?
        var km: Double?
        var lifts: [TargetLift] = []
        switch sent {
        case .ironman(let value), .halfIronman(let value), .marathon(let value), .halfMarathon(let value):
            time = value
        case .fiveToTenK(let distance, let value):
            race = distance
            time = value
        case .cyclingEvent(let distance, let value):
            km = distance
            time = value
        case .strength(let value):
            lifts = value ?? []
        case .generalFitness, .custom:
            break
        }
        return stored.targetFinishTimeS == time && stored.distance?.value == race && stored.distanceKm == km
            && (stored.lifts ?? []) == lifts
    }
}
