import Foundation

public typealias GoalPicture = HomeGoal.Picture
public typealias GoalProgress = HomeGoal.Progress

public enum RaceDistance: String, Hashable, Sendable, Codable {
    case fiveK = "5k"
    case tenK = "10k"
}

/// A strength goal's target for one lift.
public struct TargetLift: Sendable, Equatable, Codable {
    public var exerciseName: String
    public var weightKg: Double
    public var reps: Int

    public init(exerciseName: String, weightKg: Double, reps: Int) {
        self.exerciseName = exerciseName
        self.weightKg = weightKg
        self.reps = reps
    }

    private enum CodingKeys: String, CodingKey {
        case reps
        case exerciseName = "exercise_name"
        case weightKg = "weight_kg"
    }
}

/// `GET /v1/views/goals` (`GoalsView` in api.md). Order, roles and counts are derived by the app.
public struct GoalsViewData: Sendable, Equatable, Decodable {
    public struct Goal: Sendable, Equatable, Identifiable, Decodable {
        public struct Milestone: Sendable, Equatable, Decodable {
            public let date: CalendarDate
        }

        public let id: UUID
        public let name: String
        public let goalType: ServerValue<GoalType>
        public let priority: ServerValue<GoalPriority>
        public let status: ServerValue<GoalStatus>
        public let startDate: CalendarDate?
        public let targetDate: CalendarDate?
        public let milestones: [Milestone]

        private enum CodingKeys: String, CodingKey {
            case id, name, priority, status
            case goalType = "goal_type"
            case startDate = "start_date"
            case targetDate = "target_date"
            case milestones = "goal_milestones"
        }
    }

    public let today: CalendarDate
    public let goals: [Goal]
}

/// A coaching plan's description, as written by the coach.
public struct PlanOverview: Sendable, Equatable, Decodable {
    public struct Stage: Sendable, Equatable, Decodable {
        public let phase: ServerValue<PhaseName>
        public let label: String?
        public let objective: String
        public let weeklyVolume: String
        public let keySessions: [String]

        private enum CodingKeys: String, CodingKey {
            case phase, label, objective
            case weeklyVolume = "weekly_volume"
            case keySessions = "key_sessions"
        }
    }

    public let summary: String
    public let weeklyStructure: String
    public let progression: [Stage]
    public let principles: [String]
    public let assumptions: [String]

    private enum CodingKeys: String, CodingKey {
        case summary, progression, principles, assumptions
        case weeklyStructure = "weekly_structure"
    }
}

/// A stored training phase.
public struct Phase: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let name: ServerValue<PhaseName>
    public let label: String?
    public let startDate: CalendarDate
    public let endDate: CalendarDate

    private enum CodingKeys: String, CodingKey {
        case id, name, label
        case startDate = "start_date"
        case endDate = "end_date"
    }
}

/// `GET /v1/views/goals/:id` (`GoalView` in api.md).
public struct GoalViewData: Sendable, Equatable, Decodable {
    public struct Units: Sendable, Equatable, Decodable {
        public let weight: WeightUnit
        public let distance: DistanceUnit
    }

    /// By goal type; a goal type without metrics has none of them.
    public struct TargetMetrics: Sendable, Equatable, Decodable {
        public let targetFinishTimeS: Int?
        public let distance: ServerValue<RaceDistance>?
        public let distanceKm: Double?
        public let lifts: [TargetLift]?

        private enum CodingKeys: String, CodingKey {
            case distance, lifts
            case targetFinishTimeS = "target_finish_time_s"
            case distanceKm = "distance_km"
        }
    }

    public struct Milestone: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let goalId: UUID
        public let name: String
        public let date: CalendarDate
        public let kind: ServerValue<MilestoneKind>
        public let notes: String?

        private enum CodingKeys: String, CodingKey {
            case id, name, date, kind, notes
            case goalId = "goal_id"
        }
    }

    public struct Goal: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let name: String
        public let goalType: ServerValue<GoalType>
        public let priority: ServerValue<GoalPriority>
        public let status: ServerValue<GoalStatus>
        public let startDate: CalendarDate?
        public let targetDate: CalendarDate?
        public let notes: String?
        /// The text as received: a save must quote it exactly (`GoalUpdateBody.expectedUpdatedAt`).
        public let updatedAt: String
        public let milestones: [Milestone]
        public let targetMetrics: TargetMetrics
        public let image: GoalPicture

        private enum CodingKeys: String, CodingKey {
            case id, name, priority, status, notes, image
            case goalType = "goal_type"
            case startDate = "start_date"
            case targetDate = "target_date"
            case updatedAt = "updated_at"
            case milestones = "goal_milestones"
            case targetMetrics = "target_metrics"
        }
    }

    /// An active primary goal, current or upcoming.
    public struct PrimaryGoal: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let name: String
        public let priority: ServerValue<GoalPriority>
        public let status: ServerValue<GoalStatus>
        public let startDate: CalendarDate?
        public let targetDate: CalendarDate?

        private enum CodingKeys: String, CodingKey {
            case id, name, priority, status
            case startDate = "start_date"
            case targetDate = "target_date"
        }
    }

    public struct PlanName: Sendable, Equatable, Decodable {
        public let name: String
    }

    /// The latest plan request.
    public struct Request: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let status: ServerValue<RequestStatus>
        public let feedback: String?
        public let proposalId: UUID?

        private enum CodingKeys: String, CodingKey {
            case id, status, feedback
            case proposalId = "proposal_id"
        }
    }

    /// How a pending or claimed request is going.
    public enum StartState: Sendable, Equatable, Decodable {
        case building(showRetry: Bool)
        case failed(error: String?)
        case notStarted
        case unknown(String)

        private enum CodingKeys: String, CodingKey {
            case kind, showRetry, error
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            switch try values.decode(String.self, forKey: .kind) {
            case "building": self = .building(showRetry: try values.decode(Bool.self, forKey: .showRetry))
            case "failed": self = .failed(error: try values.decodeIfPresent(String.self, forKey: .error))
            case "not_started": self = .notStarted
            case let other: self = .unknown(other)
            }
        }
    }

    public struct Plan: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let goalId: UUID
        public let overview: PlanOverview?
        public let startDate: CalendarDate
        public let endDate: CalendarDate
        public let acceptedAt: Instant
        public let openEnded: Bool
        /// 0 before the start.
        public let week: Int
        /// Nil when open-ended.
        public let totalWeeks: Int?
        public let currentPhase: Phase?
        public let phases: [Phase]
        /// Cancelling the plan would skip these.
        public let upcomingCoachWorkouts: Int

        private enum CodingKeys: String, CodingKey {
            case id, overview, openEnded, week, totalWeeks, currentPhase, phases, upcomingCoachWorkouts
            case goalId = "goal_id"
            case startDate = "start_date"
            case endDate = "end_date"
            case acceptedAt = "accepted_at"
        }
    }

    public let today: CalendarDate
    public let timezone: String
    public let units: Units
    public let goal: Goal
    public let role: ServerValue<GoalRole>
    public let primaries: [PrimaryGoal]
    /// Making this goal primary would stop that goal's weekly reviews.
    public let primaryWithPlan: PlanName?
    public let progress: GoalProgress
    /// Active or paused.
    public let goalOpen: Bool
    public let request: Request?
    public let startState: StartState?
    public let showPlanRequest: Bool
    public let plan: Plan?
    /// Every week up to the goal; nil without a target date, or from a server that does not send it yet.
    public let build: Build?
    public let thisWeek: WeekTime?

    /// Planned and done time, calculated by the server.
    public struct WeekTime: Sendable, Equatable, Decodable {
        public let plannedS: Double
        public let doneS: Double
    }

    public struct Build: Sendable, Equatable, Decodable {
        public enum Kind: String, Hashable, Sendable {
            case phase, month
        }

        public struct Week: Sendable, Equatable, Decodable {
            public let weekStart: CalendarDate
            public let state: ServerValue<HomeGoal.Phases.Week.State>
            /// Nil: not planned yet.
            public let plannedS: Double?
            public let doneS: Double
        }

        public struct Group: Sendable, Equatable, Decodable {
            public let key: String
            public let label: String
            public let weeks: [Week]
        }

        public let kind: ServerValue<Kind>
        public let groups: [Group]
    }
}
