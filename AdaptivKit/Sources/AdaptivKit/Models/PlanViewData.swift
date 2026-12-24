import Foundation

/// An answer to a plan-request question: a string (choice, date or text), a number or a list of choices.
public enum AnswerValue: Sendable, Equatable, Codable {
    case string(String)
    case number(Double)
    case list([String])

    /// Nil for any other JSON, which is then treated as unanswered.
    init?(_ value: JSONValue) {
        switch value {
        case .string(let text): self = .string(text)
        case .number(let number): self = .number(number)
        case .array(let items):
            let texts = items.compactMap(\.stringValue)
            guard texts.count == items.count else { return nil }
            self = .list(texts)
        default: return nil
        }
    }

    public init(from decoder: any Decoder) throws {
        guard let value = AnswerValue(try JSONValue(from: decoder)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not an answer"))
        }
        self = value
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .string(let text): try value.encode(text)
        case .number(let number): try value.encode(number)
        case .list(let items): try value.encode(items)
        }
    }
}

/// `GET /v1/views/goals/:id/plan` (`PlanRequestView` in api.md): the plan-request form, by `state`.
public enum PlanRequestViewData: Sendable, Equatable, Decodable {
    public struct OpenRequest: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let status: ServerValue<RequestStatus>
        public let proposalId: UUID?

        private enum CodingKeys: String, CodingKey {
            case id, status
            case proposalId = "proposal_id"
        }
    }

    public enum Prefill: String, Hashable, Sendable {
        case previousRequest = "previous_request"
        case goal
    }

    public struct Form: Sendable, Equatable, Decodable {
        public struct Goal: Sendable, Equatable, Identifiable, Decodable {
            public let id: UUID
            public let name: String
            public let goalType: ServerValue<GoalType>
            public let startDate: CalendarDate?
            public let targetDate: CalendarDate?

            private enum CodingKeys: String, CodingKey {
                case id, name
                case goalType = "goal_type"
                case startDate = "start_date"
                case targetDate = "target_date"
            }
        }

        public let goal: Goal
        public let questionnaireVersion: Int
        /// Starting answers by question id; a missing key is unanswered.
        public let initial: [String: AnswerValue]
        public let prefilledFrom: ServerValue<Prefill>
        public let today: CalendarDate
        public let minEventDate: CalendarDate

        private enum CodingKeys: String, CodingKey {
            case goal, questionnaireVersion, initial, prefilledFrom, today, minEventDate
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            goal = try values.decode(Goal.self, forKey: .goal)
            questionnaireVersion = try values.decode(Int.self, forKey: .questionnaireVersion)
            initial = try values.decode([String: JSONValue].self, forKey: .initial)
                .compactMapValues(AnswerValue.init)
            prefilledFrom = try values.decode(ServerValue<Prefill>.self, forKey: .prefilledFrom)
            today = try values.decode(CalendarDate.self, forKey: .today)
            minEventDate = try values.decode(CalendarDate.self, forKey: .minEventDate)
        }
    }

    case goalClosed(goal: IDName)
    case requestOpen(goal: IDName, request: OpenRequest)
    case form(Form)
    case unknown(String)

    private enum CodingKeys: String, CodingKey {
        case state, goal, request
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(String.self, forKey: .state) {
        case "goal_closed": self = .goalClosed(goal: try values.decode(IDName.self, forKey: .goal))
        case "request_open":
            self = .requestOpen(
                goal: try values.decode(IDName.self, forKey: .goal),
                request: try values.decode(OpenRequest.self, forKey: .request))
        case "form": self = .form(try Form(from: decoder))
        case let other: self = .unknown(other)
        }
    }
}

/// A proposed new plan (`StoredPlan` in api.md).
public struct StoredPlan: Sendable, Equatable, Decodable {
    public struct Phase: Sendable, Equatable, Decodable {
        public let name: ServerValue<PhaseName>
        public let startDate: CalendarDate
        public let endDate: CalendarDate
        public let label: String?
        public let focus: String?

        private enum CodingKeys: String, CodingKey {
            case name, label, focus
            case startDate = "start_date"
            case endDate = "end_date"
        }
    }

    public struct Milestone: Sendable, Equatable, Decodable {
        public let name: String
        public let date: CalendarDate
        public let kind: ServerValue<MilestoneKind>?
        public let notes: String?
    }

    public struct Window: Sendable, Equatable, Decodable {
        public let from: CalendarDate
        public let to: CalendarDate?
    }

    public let goalId: UUID
    public let phases: [Phase]
    /// Decisions name one by its index here.
    public let milestones: [Milestone]
    public let workouts: [ScheduledWorkout]
    public let window: Window?
    public let overview: PlanOverview?

    private enum CodingKeys: String, CodingKey {
        case phases, milestones, workouts, window, overview
        case goalId = "goal_id"
    }
}

/// `GET /v1/views/goals/:id/plan/:proposalId` (`PlanReviewView` in api.md).
public struct PlanReviewViewData: Sendable, Equatable, Decodable {
    public struct Goal: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let name: String
        public let status: ServerValue<GoalStatus>
    }

    public struct Proposal: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let status: ServerValue<ProposalStatus>
        public let rationale: String
        public let decisionNote: String?
        public let decidedAt: Instant?
        public let createdAt: Instant

        private enum CodingKeys: String, CodingKey {
            case id, status, rationale
            case decisionNote = "decision_note"
            case decidedAt = "decided_at"
            case createdAt = "created_at"
        }
    }

    public struct Request: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let status: ServerValue<RequestStatus>
    }

    public enum ClosedReason: String, Hashable, Sendable {
        case goalClosed = "goal_closed"
        case notPending = "not_pending"
        case requestCancelled = "request_cancelled"
        case notReviewable = "not_reviewable"
    }

    /// Accepting would be refused.
    public struct Stale: Sendable, Equatable, Decodable {
        public let firstWorkoutDate: CalendarDate
        public let firstWorkoutPast: Bool
        public let pastPhaseCount: Int
    }

    public struct DateBounds: Sendable, Equatable, Decodable {
        public let min: CalendarDate
        public let max: CalendarDate
    }

    /// What accepting does to earlier phases.
    public struct Superseded: Sendable, Equatable, Decodable {
        public struct Trimmed: Sendable, Equatable, Decodable {
            public let phase: AdaptivKit.Phase
            public let newEndDate: CalendarDate
        }

        public let start: CalendarDate
        public let trimmed: [Trimmed]
        public let removed: [AdaptivKit.Phase]
    }

    /// Planned workouts on the plan's days.
    public struct Conflict: Sendable, Equatable, Decodable {
        public struct Existing: Sendable, Equatable, Identifiable, Decodable {
            public let id: UUID
            public let scheduledDate: CalendarDate
            public let title: String
            public let kind: ServerValue<WorkoutKind>
            public let sport: ServerValue<Sport>?
            public let status: ServerValue<PlanStatus>
            public let origin: ServerValue<Origin>?

            private enum CodingKeys: String, CodingKey {
                case id, title, kind, sport, status, origin
                case scheduledDate = "scheduled_date"
            }
        }

        public let existing: Existing
        /// Indexes into `plan.workouts`.
        public let proposedIndexes: [Int]
    }

    public let goal: Goal
    public let proposal: Proposal
    public let request: Request?
    public let today: CalendarDate
    public let timezone: String
    public let weekStart: WeekStart
    public let units: Units
    /// Nil: unreadable, and it can never be applied.
    public let plan: StoredPlan?
    /// A plan was sent that this build cannot read (a kind of workout it does not know). `plan` is nil,
    /// so that it cannot be accepted with workouts left out.
    public let planIsUnsupported: Bool
    public let overview: PlanOverview?
    public let exercises: [PlanExercise]
    /// Accept, reject and request changes are offered.
    public let reviewable: Bool
    public let closedReason: ServerValue<ClosedReason>?
    public let stale: Stale?
    /// The range a milestone may be moved in.
    public let milestoneDates: DateBounds?
    public let superseded: Superseded?
    public let conflicts: [Conflict]

    private enum CodingKeys: String, CodingKey {
        case goal, proposal, request, today, timezone, weekStart, units, plan, overview, exercises, reviewable
        case closedReason, stale, milestoneDates, superseded, conflicts
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        goal = try values.decode(Goal.self, forKey: .goal)
        proposal = try values.decode(Proposal.self, forKey: .proposal)
        request = try values.decodeIfPresent(Request.self, forKey: .request)
        today = try values.decode(CalendarDate.self, forKey: .today)
        timezone = try values.decode(String.self, forKey: .timezone)
        weekStart = try values.decode(WeekStart.self, forKey: .weekStart)
        units = try values.decode(Units.self, forKey: .units)
        var unsupported = false
        do {
            plan = try values.decodeIfPresent(StoredPlan.self, forKey: .plan)
        } catch is UnknownWorkoutKind {
            plan = nil
            unsupported = true
        }
        planIsUnsupported = unsupported
        overview = try values.decodeIfPresent(PlanOverview.self, forKey: .overview)
        exercises = try values.decode([PlanExercise].self, forKey: .exercises)
        reviewable = try values.decode(Bool.self, forKey: .reviewable)
        closedReason = try values.decodeIfPresent(ServerValue<ClosedReason>.self, forKey: .closedReason)
        stale = try values.decodeIfPresent(Stale.self, forKey: .stale)
        milestoneDates = try values.decodeIfPresent(DateBounds.self, forKey: .milestoneDates)
        superseded = try values.decodeIfPresent(Superseded.self, forKey: .superseded)
        conflicts = try values.decode([Conflict].self, forKey: .conflicts)
    }
}
