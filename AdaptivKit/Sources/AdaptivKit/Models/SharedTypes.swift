import Foundation

// The shared types of adaptiv `docs/api.md`. In every model a `null` and an absent field are both nil,
// never zero.

/// A value from a list the server may extend. A value this build does not know keeps its text
/// instead of failing the whole answer.
public enum ServerValue<Known: RawRepresentable & Hashable & Sendable>: Hashable, Sendable, Codable
where Known.RawValue == String {
    case known(Known)
    case unknown(String)

    public init(_ rawValue: String) {
        self = Known(rawValue: rawValue).map(Self.known) ?? .unknown(rawValue)
    }

    public var rawValue: String {
        switch self {
        case .known(let value): value.rawValue
        case .unknown(let text): text
        }
    }

    /// Nil for a value this build does not know.
    public var value: Known? {
        if case .known(let value) = self { value } else { nil }
    }

    public init(from decoder: any Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(String.self))
    }

    /// The text as received, so that a value this build does not know survives an edit.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// "HH:MM:SS", a local wall clock. See `TimeFormat` for display.
public typealias TimeOfDay = String

public enum Sport: String, Hashable, Sendable {
    case run, bike, swim, other
}

public enum WorkoutKind: String, Hashable, Sendable {
    case strength, cardio
}

public enum PlanStatus: String, Hashable, Sendable {
    case planned
    case inProgress = "in_progress"
    case completed, skipped, incomplete
}

public enum Severity: String, Hashable, Sendable {
    case info, caution, important
}

public enum GoalType: String, Hashable, Sendable {
    case ironman
    case halfIronman = "half_ironman"
    case marathon
    case halfMarathon = "half_marathon"
    case fiveToTenK = "5k_10k"
    case cyclingEvent = "cycling_event"
    case strength
    case generalFitness = "general_fitness"
    case custom
}

public enum GoalRole: String, Hashable, Sendable {
    case primary
    case nextPrimary = "next primary"
    case secondary
}

public enum MilestoneKind: String, Hashable, Sendable {
    case milestone, event, race
}

public enum CoachScope: String, Hashable, Sendable {
    case plansRequests = "plans:requests"
    case plansPropose = "plans:propose"
    case reviewRead = "review:read"
    case reviewPropose = "review:propose"
}

/// Who created a planned workout; `garmin`: from an activity.
public enum Origin: String, Hashable, Sendable {
    case user, adhoc, coach, garmin

    /// Training that was not planned: started on the spot, or made from a Garmin activity.
    public var isUnplanned: Bool { self == .adhoc || self == .garmin }
}

public enum SessionStatus: String, Hashable, Sendable {
    case inProgress = "in_progress"
    case paused, completed, incomplete, abandoned
}

/// `garmin`: recorded from a Garmin activity; it has no sets or events.
public enum SessionSource: String, Hashable, Sendable {
    case logged, garmin
}

public enum Muscle: String, Hashable, Sendable {
    case abdominals, abductors, adductors, biceps, calves, chest, forearms, glutes, hamstrings, lats
    case lowerBack = "lower_back"
    case middleBack = "middle_back"
    case neck, quadriceps, shoulders, traps, triceps
}

public enum ExerciseCategory: String, Hashable, Sendable {
    case upperPush = "upper_push"
    case upperPull = "upper_pull"
    case lower, core
    case fullBody = "full_body"
    case olympic, conditioning, mobility, other
}

public enum PhaseName: String, Hashable, Sendable {
    case base, build, peak, taper, recovery, custom
}

public enum StepType: String, Hashable, Sendable {
    case warmup, active, recovery, cooldown
    case `repeat`, rest
}

public enum TargetMetric: String, Hashable, Sendable {
    case hrZone = "hr_zone"
    case hrBpm = "hr_bpm"
    case powerW = "power_w"
    case cadenceRpm = "cadence_rpm"
    case paceSPerKm = "pace_s_per_km"
    case rpe
}

/// What to display; stored numbers are converted by the app. An unknown unit fails the decode.
public struct Units: Sendable, Equatable, Decodable {
    public let weight: WeightUnit
    public let distance: DistanceUnit
    public let pace: PaceUnit

    public func forSport(_ sport: String?) -> Units {
        Units(weight: weight, distance: distance, pace: pace.forSport(sport))
    }
}

public struct IDName: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let name: String
}

public enum GoalStatus: String, Hashable, Sendable {
    case active, paused, completed, archived
}

public enum GoalPriority: String, Hashable, Sendable {
    case primary, secondary
}

/// The kind of change a coach proposal makes.
public enum ChangeType: String, Hashable, Sendable {
    case reduceVolume = "reduce_volume"
    case reduceIntensity = "reduce_intensity"
    case swapWorkouts = "swap_workouts"
    case moveWorkout = "move_workout"
    case replaceExercise = "replace_exercise"
    case addWorkout = "add_workout"
    case removeWorkout = "remove_workout"
    case editWorkout = "edit_workout"
    case newPlan = "new_plan"
    case extendPlan = "extend_plan"
}

public enum ProposalClassification: String, Hashable, Sendable {
    case minor, major
}

public enum ProposalStatus: String, Hashable, Sendable {
    case pending
    case autoApplied = "auto_applied"
    case approved, rejected, applied, failed, superseded, expired
}

/// The state of a plan request.
public enum RequestStatus: String, Hashable, Sendable {
    case pending, claimed, proposed, accepted, rejected, failed, cancelled
}
