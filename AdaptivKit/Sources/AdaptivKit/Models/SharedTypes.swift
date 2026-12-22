import Foundation

// The shared types of adaptiv `docs/api.md`. In every model a `null` and an absent field are both nil,
// never zero.

/// A value from a list the server may extend. A value this build does not know keeps its text
/// instead of failing the whole answer.
public enum ServerValue<Known: RawRepresentable & Hashable & Sendable>: Hashable, Sendable, Decodable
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
