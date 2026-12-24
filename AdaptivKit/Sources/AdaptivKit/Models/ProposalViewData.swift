import Foundation

/// What a pending proposal would change, checked by the server. Texts are ready to show.
public enum ProposalDiff: Sendable, Equatable, Decodable {
    public struct Item: Sendable, Equatable, Decodable {
        public struct Change: Sendable, Equatable, Decodable {
            public let label: String
            /// "None" is no value.
            public let before: String
            public let after: String
        }

        /// `edit_workout`: the two outlines.
        public struct Replacement: Sendable, Equatable, Decodable {
            public let before: [String]
            public let after: [String]
        }

        public let workoutId: UUID
        public let title: String
        public let date: CalendarDate
        public let changes: [Change]
        public let replacement: Replacement?
    }

    public struct Removed: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let title: String
        public let date: CalendarDate
        public let status: ServerValue<PlanStatus>
    }

    /// It cannot be applied as written.
    case invalid(reason: String)
    case revise([Item])
    case remove(Removed, reason: String)
    /// Raw values in stored units.
    case create([ScheduledWorkout])
    /// A type, or a kind of workout, this build does not know.
    case unknown(String)

    private enum CodingKeys: String, CodingKey {
        case ok, type, reason, items, workout, workouts
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard try values.decode(Bool.self, forKey: .ok) else {
            self = .invalid(reason: try values.decode(String.self, forKey: .reason))
            return
        }
        switch try values.decode(String.self, forKey: .type) {
        case "revise": self = .revise(try values.decode([Item].self, forKey: .items))
        case "remove":
            self = .remove(
                try values.decode(Removed.self, forKey: .workout),
                reason: try values.decode(String.self, forKey: .reason))
        case "create":
            do {
                self = .create(try values.decode([ScheduledWorkout].self, forKey: .workouts))
            } catch is UnknownWorkoutKind {
                self = .unknown("create")
            }
        case let other: self = .unknown(other)
        }
    }
}

/// `GET /v1/views/coach/proposals/:id` (`ProposalView` in api.md), by `state`.
public enum ProposalViewData: Sendable, Equatable, Decodable {
    public struct Proposal: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let changeType: ServerValue<ChangeType>
        public let classification: ServerValue<ProposalClassification>
        public let status: ServerValue<ProposalStatus>
        public let rationale: String
        public let createdAt: Instant
        public let decidedAt: Instant?
        public let decisionNote: String?
        public let appliedRevision: Int?

        private enum CodingKeys: String, CodingKey {
            case id, classification, status, rationale
            case changeType = "change_type"
            case createdAt = "created_at"
            case decidedAt = "decided_at"
            case decisionNote = "decision_note"
            case appliedRevision = "applied_revision"
        }
    }

    public struct Exercise: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let name: String
        public let category: ServerValue<ExerciseCategory>
        public let equipment: String?
        public let instructions: String?
    }

    public struct AffectedWorkout: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let title: String
        public let scheduledDate: CalendarDate

        private enum CodingKeys: String, CodingKey {
            case id, title
            case scheduledDate = "scheduled_date"
        }
    }

    public struct Detail: Sendable, Equatable, Decodable {
        public let proposal: Proposal
        public let timezone: String
        public let weekStart: WeekStart
        public let units: Units
        /// Workouts it is about.
        public let targets: [UUID]
        public let policyRules: [PolicyRule]
        /// Present while pending, and for `add_workout` and `extend_plan` always.
        public let diff: ProposalDiff?
        public let exercises: [Exercise]
        /// Why approving would be refused now.
        public let blockers: [String]
        public let canApprove: Bool
        public let canReject: Bool
        /// Once decided.
        public let affectedWorkouts: [AffectedWorkout]
    }

    /// A new plan is reviewed on its goal. `goalId` is nil if the goal cannot be named.
    case planReview(proposalId: UUID, goalId: UUID?)
    case proposal(Detail)
    case unknown(String)

    private enum CodingKeys: String, CodingKey {
        case state, proposalId, goalId
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        switch try values.decode(String.self, forKey: .state) {
        case "plan_review":
            self = .planReview(
                proposalId: try values.decode(UUID.self, forKey: .proposalId),
                goalId: try values.decodeIfPresent(UUID.self, forKey: .goalId))
        case "proposal": self = .proposal(try Detail(from: decoder))
        case let other: self = .unknown(other)
        }
    }
}
