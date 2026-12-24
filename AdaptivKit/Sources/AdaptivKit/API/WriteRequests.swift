import Foundation

// The bodies and results of the write routes, as in api.md. `EmptyBody` is in APIClient.swift.

public struct CreateWorkoutBody: Sendable, Equatable, Encodable {
    public var workout: ScheduledWorkout
    /// Several days at once (1 to 60); nil plans on the workout's own date.
    public var dates: [CalendarDate]?

    public init(workout: ScheduledWorkout, dates: [CalendarDate]? = nil) {
        self.workout = workout
        self.dates = dates
    }
}

public struct StartAdhocBody: Sendable, Equatable, Encodable {
    public var workout: ScheduledWorkout
    /// A workout planned for today, which is skipped.
    public var replaces: UUID?

    public init(workout: ScheduledWorkout, replaces: UUID? = nil) {
        self.workout = workout
        self.replaces = replaces
    }

    private enum CodingKeys: String, CodingKey {
        case workout, replaces
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(workout, forKey: .workout)
        try values.encodeIDIfPresent(replaces, forKey: .replaces)
    }
}

public struct ReviseBody: Sendable, Equatable, Encodable {
    /// `WorkoutPlan.revision` as loaded.
    public var expectedRevision: Int
    public var workout: ScheduledWorkout
    public var reason: String?

    public init(expectedRevision: Int, workout: ScheduledWorkout, reason: String? = nil) {
        self.expectedRevision = expectedRevision
        self.workout = workout
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case workout, reason
        case expectedRevision = "expected_revision"
    }
}

public struct RescheduleBody: Sendable, Equatable, Encodable {
    public var expectedRevision: Int
    public var date: CalendarDate
    public var reason: String?

    public init(expectedRevision: Int, date: CalendarDate, reason: String? = nil) {
        self.expectedRevision = expectedRevision
        self.date = date
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case date, reason
        case expectedRevision = "expected_revision"
    }
}

public struct DeleteBody: Sendable, Equatable, Encodable {
    public var expectedRevision: Int

    public init(expectedRevision: Int) {
        self.expectedRevision = expectedRevision
    }

    private enum CodingKeys: String, CodingKey {
        case expectedRevision = "expected_revision"
    }
}

public struct SkipBody: Sendable, Equatable, Encodable {
    public var reason: String

    public init(reason: String) {
        self.reason = reason
    }
}

/// For the routes that name a planned workout: start a session, complete from or replace with an activity.
public struct PlannedWorkoutBody: Sendable, Equatable, Encodable {
    public var plannedWorkoutId: UUID

    public init(plannedWorkoutId: UUID) {
        self.plannedWorkoutId = plannedWorkoutId
    }

    private enum CodingKeys: String, CodingKey {
        case plannedWorkoutId = "planned_workout_id"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeID(plannedWorkoutId, forKey: .plannedWorkoutId)
    }
}

/// `templates/create` and `templates/:id/update`.
public struct TemplateBody: Sendable, Equatable, Encodable {
    public var workout: WorkoutDraft

    public init(workout: WorkoutDraft) {
        self.workout = workout
    }
}

public struct AssignBody: Sendable, Equatable, Encodable {
    public var dates: [CalendarDate]
    public var time: InputTime?
    public var goalId: UUID?
    /// Planned workouts on those days, skipped in favour of this one.
    public var replaceIds: [UUID]?

    public init(dates: [CalendarDate], time: InputTime? = nil, goalId: UUID? = nil, replaceIds: [UUID]? = nil) {
        self.dates = dates
        self.time = time
        self.goalId = goalId
        self.replaceIds = replaceIds
    }

    private enum CodingKeys: String, CodingKey {
        case dates, time
        case goalId = "goal_id"
        case replaceIds = "replace_ids"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(dates, forKey: .dates)
        try values.encodeIfPresent(time, forKey: .time)
        try values.encodeIDIfPresent(goalId, forKey: .goalId)
        try values.encodeIfPresent(replaceIds?.map(\.wire), forKey: .replaceIds)
    }
}

public struct AddFromCatalogBody: Sendable, Equatable, Encodable {
    /// 1 to 30.
    public var catalogIds: [UUID]

    public init(catalogIds: [UUID]) {
        self.catalogIds = catalogIds
    }

    private enum CodingKeys: String, CodingKey {
        case catalogIds = "catalog_ids"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(catalogIds.map(\.wire), forKey: .catalogIds)
    }
}

// MARK: - Results

public struct IDResult: Sendable, Equatable, Decodable {
    public let id: UUID
}

/// `workouts/create`: one id per date, in date order.
public struct PlannedDates: Sendable, Equatable, Decodable {
    public let ids: [UUID]
    public let dates: [CalendarDate]
}

/// `workouts/start-adhoc` and `templates/:id/start`.
public struct SessionStarted: Sendable, Equatable, Decodable {
    public let sessionId: UUID
    public let plannedWorkoutId: UUID

    private enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case plannedWorkoutId = "planned_workout_id"
    }
}

/// `sessions/start`.
public struct StartSessionResult: Sendable, Equatable, Decodable {
    public let sessionId: UUID

    private enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
    }
}

public struct RevisionResult: Sendable, Equatable, Decodable {
    public let id: UUID
    public let revision: Int
}

public struct WorkoutStatusResult: Sendable, Equatable, Decodable {
    public let id: UUID
    public let status: ServerValue<PlanStatus>
}

public struct AssignResult: Sendable, Equatable, Decodable {
    public let ids: [UUID]
    public let dates: [CalendarDate]
    /// How many workouts were skipped for it.
    public let replaced: Int
}

public struct AddedExercises: Sendable, Equatable, Decodable {
    /// In the order first asked for.
    public let rows: [PickerExercise]
}

/// `activities/:id/complete`. `sessionId` only when a Garmin session was made.
public struct ActivityWritten: Sendable, Equatable, Decodable {
    public let id: UUID
    public let sessionId: UUID?

    private enum CodingKeys: String, CodingKey {
        case id
        case sessionId = "session_id"
    }
}

/// `activities/:id/add-workout` and `replace`.
public struct ActivityAdded: Sendable, Equatable, Decodable {
    public let id: UUID
    public let plannedWorkoutId: UUID
    public let sessionId: UUID

    private enum CodingKeys: String, CodingKey {
        case id
        case plannedWorkoutId = "planned_workout_id"
        case sessionId = "session_id"
    }
}

// MARK: - Sessions

/// The five note fields; every write replaces all of them, so each is sent, `null` for one not set.
public struct SessionNotesInput: Sendable, Equatable, Codable {
    /// 1 to 10 in steps of 0.5.
    public var perceivedEffortRpe: Double?
    /// 1 to 5.
    public var feeling: Int?
    public var fatigue: Int?
    /// 0 to 5; 0 is "no pain", a real answer.
    public var painLevel: Int?
    public var notes: String?

    public init(
        perceivedEffortRpe: Double? = nil, feeling: Int? = nil, fatigue: Int? = nil, painLevel: Int? = nil,
        notes: String? = nil
    ) {
        self.perceivedEffortRpe = perceivedEffortRpe
        self.feeling = feeling
        self.fatigue = fatigue
        self.painLevel = painLevel
        self.notes = notes
    }

    public init(_ session: SessionInfo) {
        self.init(
            perceivedEffortRpe: session.perceivedEffortRpe, feeling: session.feeling, fatigue: session.fatigue,
            painLevel: session.painLevel, notes: session.notes)
    }

    private enum CodingKeys: String, CodingKey {
        case feeling, fatigue, notes
        case perceivedEffortRpe = "perceived_effort_rpe"
        case painLevel = "pain_level"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(perceivedEffortRpe, forKey: .perceivedEffortRpe)
        try values.encode(feeling, forKey: .feeling)
        try values.encode(fatigue, forKey: .fatigue)
        try values.encode(painLevel, forKey: .painLevel)
        try values.encode(notes, forKey: .notes)
    }
}

/// `sessions/:id/times`: `null` keeps the stored value.
public struct TimesBody: Sendable, Equatable, Encodable {
    /// "YYYY-MM-DDTHH:MM", wall clock in the profile timezone.
    public var startedLocal: String?
    public var activeDurationS: Int?
    public var reason: String?

    public init(startedLocal: String?, activeDurationS: Int?, reason: String? = nil) {
        self.startedLocal = startedLocal
        self.activeDurationS = activeDurationS
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey {
        case reason
        case startedLocal = "started_local"
        case activeDurationS = "active_duration_s"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(startedLocal, forKey: .startedLocal)
        try values.encode(activeDurationS, forKey: .activeDurationS)
        try values.encodeIfPresent(reason, forKey: .reason)
    }
}

public enum FinishOutcome: String, Sendable, Equatable, Codable {
    /// "Finish".
    case completed
    /// "End early"; needs a reason.
    case incomplete
}

/// `sessions/:id/finish`.
public struct FinishBody: Sendable, Equatable, Encodable {
    public var outcome: FinishOutcome
    public var reason: String?
    public var log: FinishLog

    public init(outcome: FinishOutcome, reason: String? = nil, log: FinishLog) {
        self.outcome = outcome
        self.reason = reason
        self.log = log
    }
}

public struct FinishResult: Sendable, Equatable, Decodable {
    public let id: UUID
    /// The stored status.
    public let status: ServerValue<SessionStatus>
}
