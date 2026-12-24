import Foundation

/// `GET /v1/views/templates` (`TemplatesView` in api.md): the general workouts.
public struct TemplatesViewData: Sendable, Equatable, Decodable {
    public struct Item: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let kind: ServerValue<WorkoutKind>
        public let sport: ServerValue<Sport>?
        public let title: String
        /// Display text made by the server, such as "5 exercises".
        public let summary: String
        public let archivedAt: Instant?
        /// "18 sets" or "4 × 8 min at 235 W", made by the server; nil when it cannot tell.
        public let detail: String?
        /// The planned time, else the sum of the steps.
        public let plannedDurationS: Int?

        private enum CodingKeys: String, CodingKey {
            case id, kind, sport, title, summary, detail, plannedDurationS
            case archivedAt = "archived_at"
        }
    }

    public let templates: [Item]
}

/// `GET /v1/views/templates/:id` (`TemplateDetailView` in api.md).
///
/// Its sessions carry what was done, so it is never a `CacheableView` (adaptiv decision A2-4, P34-2).
public struct TemplateDetailViewData: Sendable, Equatable, Decodable {
    public struct Template: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let kind: ServerValue<WorkoutKind>
        public let sport: ServerValue<Sport>?
        public let title: String
        /// The workout itself, as it is written back.
        public let payload: WorkoutDraft
        public let updatedAt: Instant
        public let archivedAt: Instant?

        private enum CodingKeys: String, CodingKey {
            case id, kind, sport, title, payload
            case updatedAt = "updated_at"
            case archivedAt = "archived_at"
        }
    }

    public struct Upcoming: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let scheduledDate: CalendarDate
        public let scheduledTime: TimeOfDay?
        public let status: ServerValue<PlanStatus>

        private enum CodingKeys: String, CodingKey {
            case id, status
            case scheduledDate = "scheduled_date"
            case scheduledTime = "scheduled_time"
        }
    }

    /// A finished session.
    public struct Session: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let kind: ServerValue<WorkoutKind>
        public let status: ServerValue<SessionStatus>
        public let startedAt: Instant
        public let endedAt: Instant?
        public let activeDurationS: Int?
        /// Strength only, as is `exerciseCount`.
        public let setCount: Int?
        public let exerciseCount: Int?
        /// Cardio only, as is `cardioDurationS`.
        public let distanceM: Double?
        public let cardioDurationS: Double?

        private enum CodingKeys: String, CodingKey {
            case id, kind, status
            case startedAt = "started_at"
            case endedAt = "ended_at"
            case activeDurationS = "active_duration_s"
            case setCount = "set_count"
            case exerciseCount = "exercise_count"
            case distanceM = "distance_m"
            case cardioDurationS = "cardio_duration_s"
        }
    }

    public let template: Template
    public let timezone: String
    public let units: Units
    public let weekStart: WeekStart
    public let today: CalendarDate
    public let exercises: [PlanExercise]
    /// Goals it may be assigned to.
    public let goals: [IDName]
    /// Planned or running copies from today on.
    public let upcoming: [Upcoming]
    /// One page, newest first.
    public let sessions: [Session]
    public let nextCursor: String?
    /// A workout is running, so none can be started.
    public let hasActiveSession: Bool
}
