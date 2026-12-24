import Foundation

// The bodies and results of the goal, plan and coach writes, as in api.md. A field without `?` there
// is sent as `null` when nil; an optional one is left out.

/// The goal's type and the targets that type allows, so that no other key can be sent.
public enum GoalTarget: Sendable, Equatable {
    case ironman(finishTimeS: Int?)
    case halfIronman(finishTimeS: Int?)
    case marathon(finishTimeS: Int?)
    case halfMarathon(finishTimeS: Int?)
    case fiveToTenK(distance: RaceDistance, finishTimeS: Int?)
    /// `distanceKm` is kilometres, not metres.
    case cyclingEvent(distanceKm: Double?, finishTimeS: Int?)
    case strength(lifts: [TargetLift]?)
    case generalFitness
    case custom

    public var goalType: GoalType {
        switch self {
        case .ironman: .ironman
        case .halfIronman: .halfIronman
        case .marathon: .marathon
        case .halfMarathon: .halfMarathon
        case .fiveToTenK: .fiveToTenK
        case .cyclingEvent: .cyclingEvent
        case .strength: .strength
        case .generalFitness: .generalFitness
        case .custom: .custom
        }
    }
}

/// `goals/create` (`GoalBody`), and the fields of `goals/:id/update`.
public struct GoalBody: Sendable, Equatable, Encodable {
    /// 1 to 120 characters.
    public var name: String
    public var priority: GoalPriority
    /// Nil: already started.
    public var startDate: CalendarDate?
    /// Nil: ongoing.
    public var targetDate: CalendarDate?
    public var notes: String?
    public var target: GoalTarget

    public init(
        name: String, priority: GoalPriority, startDate: CalendarDate? = nil, targetDate: CalendarDate? = nil,
        notes: String? = nil, target: GoalTarget
    ) {
        self.name = name
        self.priority = priority
        self.startDate = startDate
        self.targetDate = targetDate
        self.notes = notes
        self.target = target
    }

    private enum CodingKeys: String, CodingKey {
        case name, priority, notes
        case startDate = "start_date"
        case targetDate = "target_date"
        case goalType = "goal_type"
        case targetMetrics = "target_metrics"
    }

    private enum MetricKeys: String, CodingKey {
        case distance, lifts
        case targetFinishTimeS = "target_finish_time_s"
        case distanceKm = "distance_km"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(name, forKey: .name)
        try values.encode(priority.rawValue, forKey: .priority)
        try values.encode(startDate, forKey: .startDate)
        try values.encode(targetDate, forKey: .targetDate)
        try values.encode(notes, forKey: .notes)
        try values.encode(target.goalType.rawValue, forKey: .goalType)
        var metrics = values.nestedContainer(keyedBy: MetricKeys.self, forKey: .targetMetrics)
        switch target {
        case .ironman(let time), .halfIronman(let time), .marathon(let time), .halfMarathon(let time):
            try metrics.encodeIfPresent(time, forKey: .targetFinishTimeS)
        case .fiveToTenK(let distance, let time):
            try metrics.encode(distance, forKey: .distance)
            try metrics.encodeIfPresent(time, forKey: .targetFinishTimeS)
        case .cyclingEvent(let distanceKm, let time):
            try metrics.encodeIfPresent(distanceKm, forKey: .distanceKm)
            try metrics.encodeIfPresent(time, forKey: .targetFinishTimeS)
        case .strength(let lifts):
            try metrics.encodeIfPresent(lifts, forKey: .lifts)
        case .generalFitness, .custom:
            break
        }
    }
}

public struct GoalUpdateBody: Sendable, Equatable, Encodable {
    public var goal: GoalBody
    /// `GoalViewData.Goal.updatedAt`, unchanged.
    public var expectedUpdatedAt: String

    public init(goal: GoalBody, expectedUpdatedAt: String) {
        self.goal = goal
        self.expectedUpdatedAt = expectedUpdatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case expectedUpdatedAt = "expected_updated_at"
    }

    public func encode(to encoder: any Encoder) throws {
        try goal.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(expectedUpdatedAt, forKey: .expectedUpdatedAt)
    }
}

public struct GoalStatusBody: Sendable, Equatable, Encodable {
    public var status: GoalStatus

    public init(status: GoalStatus) {
        self.status = status
    }

    private enum CodingKeys: String, CodingKey {
        case status
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(status.rawValue, forKey: .status)
    }
}

/// `milestones/create` and `milestones/:milestoneId/update`.
public struct MilestoneBody: Sendable, Equatable, Encodable {
    public var name: String
    public var date: CalendarDate
    public var kind: MilestoneKind
    public var notes: String?

    public init(name: String, date: CalendarDate, kind: MilestoneKind, notes: String? = nil) {
        self.name = name
        self.date = date
        self.kind = kind
        self.notes = notes
    }

    private enum CodingKeys: String, CodingKey {
        case name, date, kind, notes
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(name, forKey: .name)
        try values.encode(date, forKey: .date)
        try values.encode(kind.rawValue, forKey: .kind)
        try values.encode(notes, forKey: .notes)
    }
}

public struct PlanRequestBody: Sendable, Equatable, Encodable {
    /// By question id; leave an unanswered question out.
    public var answers: [String: AnswerValue]

    public init(answers: [String: AnswerValue]) {
        self.answers = answers
    }
}

public struct PlanCancelBody: Sendable, Equatable, Encodable {
    public var reason: String?

    public init(reason: String? = nil) {
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case reason
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(reason, forKey: .reason)
    }
}

/// `plan-proposals/:id/apply`.
public struct PlanDecisions: Sendable, Equatable, Encodable {
    /// Exactly one for each of `plan.milestones`.
    public struct Milestone: Sendable, Equatable, Encodable {
        public var index: Int
        public var keep: Bool
        /// To move a kept one.
        public var date: CalendarDate?

        public init(index: Int, keep: Bool, date: CalendarDate? = nil) {
            self.index = index
            self.keep = keep
            self.date = date
        }
    }

    /// One left out is kept.
    public struct Conflict: Sendable, Equatable, Encodable {
        public enum Action: String, Sendable, Encodable {
            case keep, replace
        }

        public var plannedWorkoutId: UUID
        public var action: Action

        public init(plannedWorkoutId: UUID, action: Action) {
            self.plannedWorkoutId = plannedWorkoutId
            self.action = action
        }

        private enum CodingKeys: String, CodingKey {
            case action
            case plannedWorkoutId = "planned_workout_id"
        }

        public func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encodeID(plannedWorkoutId, forKey: .plannedWorkoutId)
            try values.encode(action, forKey: .action)
        }
    }

    public var milestones: [Milestone]
    public var conflicts: [Conflict]

    public init(milestones: [Milestone], conflicts: [Conflict]) {
        self.milestones = milestones
        self.conflicts = conflicts
    }
}

public struct PlanRejectBody: Sendable, Equatable, Encodable {
    public var note: String?

    public init(note: String? = nil) {
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case note
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(note, forKey: .note)
    }
}

public struct PlanChangesBody: Sendable, Equatable, Encodable {
    /// 1 to 2000 characters after trimming.
    public var feedback: String

    public init(feedback: String) {
        self.feedback = feedback
    }
}

public struct ProposalRejectBody: Sendable, Equatable, Encodable {
    public var note: String?

    public init(note: String? = nil) {
        self.note = note
    }

    private enum CodingKeys: String, CodingKey {
        case note
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(note, forKey: .note)
    }
}

// MARK: - Results

public struct GoalUpdated: Sendable, Equatable, Decodable {
    public let id: UUID
    /// The new stamp, as received.
    public let updatedAt: String

    private enum CodingKeys: String, CodingKey {
        case id
        case updatedAt = "updated_at"
    }
}

public struct GoalStatusResult: Sendable, Equatable, Decodable {
    public let id: UUID
    public let status: ServerValue<GoalStatus>
}

public struct MadePrimary: Sendable, Equatable, Decodable {
    public let id: UUID
    /// Nil: it replaced the primary goal now.
    public let startsLater: CalendarDate?

    private enum CodingKeys: String, CodingKey {
        case id
        case startsLater = "starts_later"
    }
}

/// The request is saved whatever the start of the coach came to.
public struct CoachStarted: Sendable, Equatable, Decodable {
    public enum Outcome: String, Hashable, Sendable {
        case fired, skipped, failed
    }

    public struct Start: Sendable, Equatable, Decodable {
        public let outcome: ServerValue<Outcome>
        /// Only for `failed`.
        public let error: String?
    }

    /// The plan request.
    public let id: UUID
    public let start: Start
}

public struct PlanCancelled: Sendable, Equatable, Decodable {
    public let id: UUID
    public let skippedWorkouts: Int
    public let phasesTrimmed: Int
    public let phasesDeleted: Int
    public let proposalsExpired: Int
    public let requestsCancelled: Int

    private enum CodingKeys: String, CodingKey {
        case id
        case skippedWorkouts = "skipped_workouts"
        case phasesTrimmed = "phases_trimmed"
        case phasesDeleted = "phases_deleted"
        case proposalsExpired = "proposals_expired"
        case requestsCancelled = "requests_cancelled"
    }
}

public struct PlanApplied: Sendable, Equatable, Decodable {
    public let id: UUID
    public let goalId: UUID
    public let phases: Int
    public let milestones: Int
    public let workouts: Int
    public let replaced: Int

    private enum CodingKeys: String, CodingKey {
        case id, phases, milestones, workouts, replaced
        case goalId = "goal_id"
    }
}

public struct ProposalApproved: Sendable, Equatable, Decodable {
    public struct Revised: Sendable, Equatable, Decodable {
        public let workoutId: UUID
        public let revision: Int

        private enum CodingKeys: String, CodingKey {
            case revision
            case workoutId = "workout_id"
        }
    }

    public let id: UUID
    /// Of the first targeted workout; nil when nothing was targeted.
    public let appliedRevision: Int?
    public let revised: [Revised]
    public let created: [UUID]
    public let skipped: [UUID]

    private enum CodingKeys: String, CodingKey {
        case id, revised, created, skipped
        case appliedRevision = "applied_revision"
    }
}
