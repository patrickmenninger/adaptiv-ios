import Foundation

/// One weekly review in a list.
public struct ReportRow: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let dataWindowStart: CalendarDate
    public let dataWindowEnd: CalendarDate
    public let generatedAt: Instant
    /// `generatedAt` as received: the cursor for older reviews needs every digit.
    public let generatedAtText: String
    public let summary: String

    private enum CodingKeys: String, CodingKey {
        case id, summary
        case dataWindowStart = "data_window_start"
        case dataWindowEnd = "data_window_end"
        case generatedAt = "generated_at"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        dataWindowStart = try values.decode(CalendarDate.self, forKey: .dataWindowStart)
        dataWindowEnd = try values.decode(CalendarDate.self, forKey: .dataWindowEnd)
        generatedAt = try values.decode(Instant.self, forKey: .generatedAt)
        generatedAtText = try values.decode(String.self, forKey: .generatedAt)
        summary = try values.decode(String.self, forKey: .summary)
    }
}

public struct PolicyRule: Sendable, Equatable, Identifiable, Decodable {
    public let id: String
    public let passed: Bool
    public let reason: String
}

/// `GET /v1/views/coach` (`CoachView` in api.md).
public struct CoachViewData: Sendable, Equatable, Decodable {
    /// Why no weekly review is due.
    public enum WeeklyReason: String, Hashable, Sendable {
        case notEnabled = "not_enabled"
        case noPrimaryGoal = "no_primary_goal"
        case noActivePlan = "no_active_plan"
        case noPlannedAhead = "no_planned_ahead"
        case nothingToReview = "nothing_to_review"
        case alreadyReviewed = "already_reviewed"
    }

    public struct OtherPlan: Sendable, Equatable, Decodable {
        public let goalId: UUID
        public let goalName: String
    }

    /// The check recorded when the change was proposed; may be empty.
    public struct PolicyResult: Sendable, Equatable, Decodable {
        public let classification: ServerValue<ProposalClassification>?
        public let rules: [PolicyRule]?
        /// Workout id to the revision seen when proposed.
        public let revisions: [String: Int]?

        private enum CodingKeys: String, CodingKey {
            case classification, rules, revisions
        }

        public init(from decoder: any Decoder) throws {
            let values = try? decoder.container(keyedBy: CodingKeys.self)
            classification = try? values?.decode(ServerValue<ProposalClassification>.self, forKey: .classification)
            rules = try? values?.decode([PolicyRule].self, forKey: .rules)
            revisions = try? values?.decode([String: Int].self, forKey: .revisions)
        }
    }

    public struct ProposalRow: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let changeType: ServerValue<ChangeType>
        public let classification: ServerValue<ProposalClassification>
        public let status: ServerValue<ProposalStatus>
        public let rationale: String
        /// As the coach wrote it, not guaranteed to be valid. `/coach/proposals/:id` has a checked diff.
        public let payload: JSONValue?
        public let policyResult: PolicyResult?
        public let targetPlannedWorkoutId: UUID?
        public let decidedAt: Instant?
        public let decisionNote: String?
        public let appliedRevision: Int?
        public let createdAt: Instant

        private enum CodingKeys: String, CodingKey {
            case id, classification, status, rationale, payload
            case changeType = "change_type"
            case policyResult = "policy_result"
            case targetPlannedWorkoutId = "target_planned_workout_id"
            case decidedAt = "decided_at"
            case decisionNote = "decision_note"
            case appliedRevision = "applied_revision"
            case createdAt = "created_at"
        }
    }

    /// The current state of a workout a proposal is about.
    public struct Head: Sendable, Equatable, Decodable {
        public let title: String
        public let scheduledDate: CalendarDate
        public let status: ServerValue<PlanStatus>
        public let revision: Int?
        public let goalId: UUID?

        private enum CodingKeys: String, CodingKey {
            case title, status, revision
            case scheduledDate = "scheduled_date"
            case goalId = "goal_id"
        }
    }

    public struct Latest: Sendable, Equatable, Decodable {
        public struct Report: Sendable, Equatable, Decodable {
            public let id: UUID?
            public let summary: String
            public let generatedAt: Instant
            public let dataWindowStart: CalendarDate
            public let dataWindowEnd: CalendarDate

            private enum CodingKeys: String, CodingKey {
                case id, summary
                case generatedAt = "generated_at"
                case dataWindowStart = "data_window_start"
                case dataWindowEnd = "data_window_end"
            }
        }

        public let report: Report
        public let recommendations: [Recommendation]
    }

    public let timezone: String
    /// The active primary goal.
    public let primary: IDName?
    public let hasActivePlan: Bool
    /// Nil: a weekly review is due.
    public let weeklyReason: ServerValue<WeeklyReason>?
    public let otherActivePlan: OtherPlan?
    /// Newest first.
    public let pending: [ProposalRow]
    /// Newest decision first.
    public let decided: [ProposalRow]
    /// By workout id.
    public let heads: [UUID: Head]
    /// By pending proposal id: the first reason approving would be refused.
    public let blocked: [UUID: String]
    /// By decided proposal id: the workouts it created or revised.
    public let audited: [UUID: [UUID]]
    public let latest: Latest?
    public let earlier: [ReportRow]?
    public let hasMoreEarlier: Bool?

    private enum CodingKeys: String, CodingKey {
        case timezone, primary, hasActivePlan, weeklyReason, otherActivePlan, pending, decided, heads, blocked
        case audited, latest, earlier, hasMoreEarlier
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        timezone = try values.decode(String.self, forKey: .timezone)
        primary = try values.decodeIfPresent(IDName.self, forKey: .primary)
        hasActivePlan = try values.decode(Bool.self, forKey: .hasActivePlan)
        weeklyReason = try values.decodeIfPresent(ServerValue<WeeklyReason>.self, forKey: .weeklyReason)
        otherActivePlan = try values.decodeIfPresent(OtherPlan.self, forKey: .otherActivePlan)
        pending = try values.decode([ProposalRow].self, forKey: .pending)
        decided = try values.decode([ProposalRow].self, forKey: .decided)
        heads = try values.decodeByID(Head.self, forKey: .heads)
        blocked = values.contains(.blocked) ? try values.decodeByID(String.self, forKey: .blocked) : [:]
        audited = try values.decodeByID([UUID].self, forKey: .audited)
        latest = try values.decodeIfPresent(Latest.self, forKey: .latest)
        earlier = try values.decodeIfPresent([ReportRow].self, forKey: .earlier)
        hasMoreEarlier = try values.decodeIfPresent(Bool.self, forKey: .hasMoreEarlier)
    }
}

/// `GET /v1/views/coach/reports`: weekly reviews, newest first. `summary` is only its first line.
public struct ReportsViewData: Sendable, Equatable, Decodable {
    public let timezone: String
    public let rows: [ReportRow]
    /// A cursor was used: an empty page then means "nothing older".
    public let older: Bool
    public let nextCursor: String?
}

/// `GET /v1/views/coach/reports/:id`.
public struct ReportViewData: Sendable, Equatable, Decodable {
    public struct Report: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let summary: String
        public let generatedAt: Instant
        public let dataWindowStart: CalendarDate
        public let dataWindowEnd: CalendarDate
        /// Markdown as the coach wrote it: untrusted text.
        public let bodyMd: String

        private enum CodingKeys: String, CodingKey {
            case id, summary
            case generatedAt = "generated_at"
            case dataWindowStart = "data_window_start"
            case dataWindowEnd = "data_window_end"
            case bodyMd = "body_md"
        }
    }

    public let timezone: String
    public let report: Report
    public let recommendations: [Recommendation]
}

/// `GET /v1/views/coach/memory`: the coach's notes, most recently updated first.
public struct MemoryViewData: Sendable, Equatable, Decodable {
    public enum Category: String, Hashable, Sendable {
        case health, injury
        case trainingResponse = "training_response"
        case recovery, preferences, schedule, performance, other
    }

    public enum NoteStatus: String, Hashable, Sendable {
        case active, retired
    }

    public struct Note: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let category: ServerValue<Category>
        public let title: String
        /// Plain text.
        public let body: String
        public let evidenceFrom: CalendarDate?
        public let evidenceTo: CalendarDate?
        public let updatedAt: Instant
        public let status: ServerValue<NoteStatus>
        public let retiredReason: String?
        public let goalId: UUID?
        public let goalName: String?

        private enum CodingKeys: String, CodingKey {
            case id, category, title, body, status, goalName
            case evidenceFrom = "evidence_from"
            case evidenceTo = "evidence_to"
            case updatedAt = "updated_at"
            case retiredReason = "retired_reason"
            case goalId = "goal_id"
        }
    }

    public let timezone: String
    public let notes: [Note]
}
