import Foundation

/// `GET /v1/views/workouts/:id` (`WorkoutView` in api.md). Numbers are in stored units.
///
/// `linkedActivity` is Garmin activity data, so never a `CacheableView` (rule P34-2).
public struct WorkoutViewData: Sendable, Equatable, Decodable {
    public struct Revision: Sendable, Equatable, Decodable {
        public enum Source: String, Hashable, Sendable {
            case user
            case coachAuto = "coach_auto"
            case coachApproved = "coach_approved"
        }

        public let revision: Int
        public let createdAt: Instant
        public let changeSource: ServerValue<Source>
        public let reason: String?

        private enum CodingKeys: String, CodingKey {
            case revision, reason
            case createdAt = "created_at"
            case changeSource = "change_source"
        }
    }

    public struct Session: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let status: ServerValue<SessionStatus>
        public let kind: ServerValue<WorkoutKind>
        public let source: ServerValue<SessionSource>
        public let startedAt: Instant

        private enum CodingKeys: String, CodingKey {
            case id, status, kind, source
            case startedAt = "started_at"
        }
    }

    /// The session to resume.
    public struct ActiveSession: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let status: ServerValue<SessionStatus>
    }

    public enum MenuAction: String, Hashable, Sendable {
        case edit, reschedule, skip, unskip, delete
    }

    public let workout: WorkoutPlan
    public let timezone: String
    public let units: Units
    /// The exercises the sets and steps name.
    public let exercises: [PlanExercise]
    public let goal: IDName?
    public let phaseName: ServerValue<PhaseName>?
    /// The general workout it was planned from.
    public let templateTitle: String?
    public let revisions: [Revision]
    /// Newest first.
    public let sessions: [Session]
    public let activeSession: ActiveSession?
    public let linkedActivity: LinkedActivity?
    public let recommendations: [Recommendation]
    public let deleteSummary: DeleteSummary
    public let menuActions: [ServerValue<MenuAction>]
    public let canStart: Bool
    /// Skipped because another workout replaced it.
    public let replaced: Bool
    /// By exercise id. Nil: could not be read.
    public let last: [String: LastSet]?
    /// By step id. Nil: could not be read.
    public let lastSteps: [String: StepAverages]?
}

/// A planned workout as stored.
public struct WorkoutPlan: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let scheduledDate: CalendarDate
    public let scheduledTime: TimeOfDay?
    /// Differs from `scheduledDate` when rescheduled.
    public let originalScheduledDate: CalendarDate
    public let kind: ServerValue<WorkoutKind>
    /// Nil for strength.
    public let sport: ServerValue<Sport>?
    public let title: String
    public let instructions: String?
    public let plannedDurationS: Int?
    public let goalId: UUID?
    public let phaseId: UUID?
    public let status: ServerValue<PlanStatus>
    public let statusReason: String?
    /// An edit must name the revision it saw.
    public let revision: Int
    public let origin: ServerValue<Origin>
    public let replacedByPlannedWorkoutId: UUID?
    public let templateId: UUID?
    /// Strength; empty for cardio.
    public let plannedExercises: [PlannedExercise]
    /// Cardio; empty for strength. A flat list, see `CardioStep`.
    public let plannedCardioSteps: [CardioStep]

    private enum CodingKeys: String, CodingKey {
        case id, kind, sport, title, instructions, status, revision, origin
        case scheduledDate = "scheduled_date"
        case scheduledTime = "scheduled_time"
        case originalScheduledDate = "original_scheduled_date"
        case plannedDurationS = "planned_duration_s"
        case goalId = "goal_id"
        case phaseId = "phase_id"
        case statusReason = "status_reason"
        case replacedByPlannedWorkoutId = "replaced_by_planned_workout_id"
        case templateId = "template_id"
        case plannedExercises = "planned_exercises"
        case plannedCardioSteps = "planned_cardio_steps"
    }
}

public struct PlannedExercise: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let exerciseId: UUID
    public let position: Int
    public let restS: Int?
    public let instructions: String?
    /// By position.
    public let plannedSets: [PlannedSet]

    private enum CodingKeys: String, CodingKey {
        case id, position, instructions
        case exerciseId = "exercise_id"
        case restS = "rest_s"
        case plannedSets = "planned_sets"
    }
}

public struct PlannedSet: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let position: Int
    public let targetReps: Int?
    /// Only for a rep range.
    public let targetRepsMax: Int?
    public let targetWeightKg: Double?
    public let targetRpe: Double?

    private enum CodingKeys: String, CodingKey {
        case id, position
        case targetReps = "target_reps"
        case targetRepsMax = "target_reps_max"
        case targetWeightKg = "target_weight_kg"
        case targetRpe = "target_rpe"
    }
}

/// A stored cardio step. Steps are a flat list: a `repeat` has `repeatCount`, and its children name it
/// in `parentStepId`. The nested form that is written is `InputStep`.
public struct CardioStep: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let parentStepId: UUID?
    /// Order among siblings, from 0. The list itself need not be in this order.
    public let position: Int
    public let stepType: ServerValue<StepType>
    public let repeatCount: Int?
    public let durationS: Int?
    public let distanceM: Double?
    public let notes: String?
    public let targets: [CardioTarget]
    /// A movement, only in "other" workouts.
    public let exerciseId: UUID?

    private enum CodingKeys: String, CodingKey {
        case id, position, notes, targets
        case parentStepId = "parent_step_id"
        case stepType = "step_type"
        case repeatCount = "repeat_count"
        case durationS = "duration_s"
        case distanceM = "distance_m"
        case exerciseId = "exercise_id"
    }
}

/// `low` <= `high`, in the unit of the metric (seconds per km for pace).
public struct CardioTarget: Sendable, Equatable, Codable {
    public let metric: ServerValue<TargetMetric>
    public let low: Double
    public let high: Double

    public init(metric: ServerValue<TargetMetric>, low: Double, high: Double) {
        self.metric = metric
        self.low = low
        self.high = high
    }
}

/// Only the values of a `confirmed` link are the workout's numbers.
public struct LinkedActivity: Sendable, Equatable, Decodable {
    public enum Status: String, Hashable, Sendable {
        case suggested, confirmed
    }

    public let linkStatus: ServerValue<Status>
    public let activity: ActivitySummary

    private enum CodingKeys: String, CodingKey {
        case activity
        case linkStatus = "link_status"
    }
}

public struct ActivitySummary: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    /// Garmin's type key.
    public let sport: String?
    public let startTime: Instant
    public let durationS: Double?
    public let distanceM: Double?
    public let avgHrBpm: Double?

    private enum CodingKeys: String, CodingKey {
        case id, sport
        case startTime = "start_time"
        case durationS = "duration_s"
        case distanceM = "distance_m"
        case avgHrBpm = "avg_hr_bpm"
    }
}

/// A note of the coach.
public struct Recommendation: Sendable, Equatable, Identifiable, Decodable {
    public enum Topic: String, Hashable, Sendable {
        case training, nutrition, recovery, other
    }

    public let id: UUID
    public let reportId: UUID
    public let plannedWorkoutId: UUID?
    public let sessionId: UUID?
    public let date: CalendarDate?
    public let severity: ServerValue<Severity>
    public let topic: ServerValue<Topic>
    public let title: String
    /// Plain text.
    public let body: String
    public let createdAt: Instant

    private enum CodingKeys: String, CodingKey {
        case id, date, severity, topic, title, body
        case reportId = "report_id"
        case plannedWorkoutId = "planned_workout_id"
        case sessionId = "session_id"
        case createdAt = "created_at"
    }
}

/// What deleting the workout would remove; dates are in the profile timezone.
public struct DeleteSummary: Sendable, Equatable, Decodable {
    public struct Logged: Sendable, Equatable, Decodable {
        public let count: Int
        public let latestDate: CalendarDate?
    }

    public struct LoggedStrength: Sendable, Equatable, Decodable {
        public let count: Int
        public let setCount: Int
        public let latestDate: CalendarDate?
    }

    public let origin: ServerValue<Origin>
    public let garmin: Logged
    public let loggedStrength: LoggedStrength
    public let loggedCardio: Logged
    public let linkedActivities: Int
}
