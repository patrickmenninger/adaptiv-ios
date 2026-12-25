import Foundation

/// `GET /v1/views/planning` (`PlanningView` in api.md): what the workout builders need.
public struct PlanningViewData: Sendable, Equatable, Decodable {
    public let today: CalendarDate
    public let timezone: String
    public let weekStart: WeekStart
    public let units: Units
    /// Active or paused goals: a new workout may belong to these.
    public let goals: [IDName]
    /// Every goal, so that an edit can keep a finished one.
    public let allGoals: [IDName]
    /// The whole library, archived exercises included.
    public let exercises: [PickerExercise]
}

/// A library exercise in the picker.
public struct PickerExercise: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let name: String
    public let category: ServerValue<ExerciseCategory>
    public let equipment: String?
    public let defaultRestS: Int?
    public let primaryMuscles: [ServerValue<Muscle>]?
    public let secondaryMuscles: [ServerValue<Muscle>]?
    /// Offer only those with nil, plus any the plan already names.
    public let archivedAt: Instant?

    init(
        id: UUID, name: String, category: ServerValue<ExerciseCategory>, equipment: String?, defaultRestS: Int?,
        primaryMuscles: [ServerValue<Muscle>]?, secondaryMuscles: [ServerValue<Muscle>]?, archivedAt: Instant?
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.equipment = equipment
        self.defaultRestS = defaultRestS
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.archivedAt = archivedAt
    }

    /// One that was just added, so that it can be used before the library is read again.
    public init(id: UUID, _ body: ExerciseBody) {
        self.init(
            id: id, name: body.name, category: body.category, equipment: body.equipment,
            defaultRestS: body.defaultRestS, primaryMuscles: body.primaryMuscles,
            secondaryMuscles: body.secondaryMuscles, archivedAt: nil)
    }

    /// The same one, no longer archived.
    public var restored: PickerExercise {
        PickerExercise(
            id: id, name: name, category: category, equipment: equipment, defaultRestS: defaultRestS,
            primaryMuscles: primaryMuscles, secondaryMuscles: secondaryMuscles, archivedAt: nil)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, category, equipment
        case defaultRestS = "default_rest_s"
        case primaryMuscles = "primary_muscles"
        case secondaryMuscles = "secondary_muscles"
        case archivedAt = "archived_at"
    }
}

/// An exercise a plan or session names, archived ones included.
public struct PlanExercise: Sendable, Equatable, Identifiable, Decodable {
    /// Done without a weight, so a set without one is not missing anything.
    public var isBodyWeight: Bool { equipment?.lowercased().contains("body") == true }

    public let id: UUID
    public let name: String
    public let category: ServerValue<ExerciseCategory>
    public let equipment: String?
    public let primaryMuscles: [ServerValue<Muscle>]?
    public let secondaryMuscles: [ServerValue<Muscle>]?

    private enum CodingKeys: String, CodingKey {
        case id, name, category, equipment
        case primaryMuscles = "primary_muscles"
        case secondaryMuscles = "secondary_muscles"
    }
}

/// `GET /v1/views/assign-conflicts` (`AssignConflictsView` in api.md).
public struct AssignConflictsViewData: Sendable, Equatable, Decodable {
    public struct Day: Sendable, Equatable, Decodable {
        public struct Workout: Sendable, Equatable, Identifiable, Decodable {
            public let id: UUID
            public let title: String
            public let kind: ServerValue<WorkoutKind>
            public let sport: ServerValue<Sport>?
            public let scheduledTime: TimeOfDay?

            private enum CodingKeys: String, CodingKey {
                case id, title, kind, sport
                case scheduledTime = "scheduled_time"
            }
        }

        public let date: CalendarDate
        public let workouts: [Workout]
    }

    /// Only days with a planned workout, oldest first.
    public let days: [Day]
}

/// `GET /v1/views/active-session` (`ActiveSessionView` in api.md): the workout in progress or paused.
///
/// Changes from moment to moment, so never a `CacheableView`.
public struct ActiveSessionViewData: Sendable, Equatable, Decodable {
    public struct Session: Sendable, Equatable, Identifiable, Decodable {
        public struct Event: Sendable, Equatable, Decodable {
            public enum Kind: String, Hashable, Sendable {
                case start, pause, resume, finish
                case editTimes = "edit_times"
            }

            public let event: ServerValue<Kind>
            public let at: Instant
        }

        public let id: UUID
        public let status: ServerValue<SessionStatus>
        public let kind: ServerValue<WorkoutKind>
        /// Nil without a plan.
        public let title: String?
        public let sport: ServerValue<Sport>?
        /// For the live clock.
        public let events: [Event]
    }

    /// Nil when nothing is running.
    public let session: Session?
}
