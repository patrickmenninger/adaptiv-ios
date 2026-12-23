import Foundation

// The live shapes of `GET /v1/views/sessions/:id` and `GET /v1/views/performance` (api.md).
// Never a `CacheableView`: a running session changes from moment to moment.

/// A pause, resume or other moment of a session.
public typealias SessionEvent = ActiveSessionViewData.Session.Event

/// The plan the logger starts from, weights in kg.
public struct LivePlanBlock: Sendable, Equatable, Decodable {
    public struct PlanSet: Sendable, Equatable, Decodable {
        public let plannedSetId: UUID
        public let reps: Int?
        public let weightKg: Double?
        public let rpe: Double?

        private enum CodingKeys: String, CodingKey {
            case reps, rpe
            case plannedSetId = "planned_set_id"
            case weightKg = "weight_kg"
        }
    }

    public let plannedExerciseId: UUID
    public let exerciseId: UUID
    public let restS: Int?
    public let sets: [PlanSet]

    private enum CodingKeys: String, CodingKey {
        case sets
        case plannedExerciseId = "planned_exercise_id"
        case exerciseId = "exercise_id"
        case restS = "rest_s"
    }
}

/// Earlier sets of one exercise.
public struct ExercisePerformance: Sendable, Equatable, Decodable {
    public struct Session: Sendable, Equatable, Identifiable, Decodable {
        public let sessionId: UUID
        public let date: CalendarDate
        public let sets: [PlainSet]

        public var id: UUID { sessionId }
    }

    /// `e1rm` is the app's estimate, in kg.
    public struct Best: Sendable, Equatable, Decodable {
        public let reps: Int
        public let weightKg: Double
        public let e1rm: Double
        public let date: CalendarDate

        private enum CodingKeys: String, CodingKey {
            case reps, e1rm, date
            case weightKg = "weight_kg"
        }
    }

    /// Up to 3, newest first.
    public let sessions: [Session]
    public let best: Best?
}

extension KeyedDecodingContainer {
    /// An object keyed by id, which `Codable` cannot decode into a UUID dictionary by itself.
    func decodeByID<Value: Decodable>(_ type: Value.Type, forKey key: Key) throws -> [UUID: Value] {
        let raw = try decode([String: Value].self, forKey: key)
        var result: [UUID: Value] = [:]
        for (text, value) in raw {
            guard let id = UUID(uuidString: text) else {
                throw DecodingError.dataCorruptedError(
                    forKey: key, in: self, debugDescription: "A key is not a UUID")
            }
            result[id] = value
        }
        return result
    }
}

/// `GET /v1/views/performance`: an exercise without history is absent.
public struct PerformanceViewData: Sendable, Equatable, Decodable {
    public let performance: [UUID: ExercisePerformance]

    private enum CodingKeys: String, CodingKey {
        case performance
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        performance = try values.decodeByID(ExercisePerformance.self, forKey: .performance)
    }
}

public struct LiveStrengthView: Sendable, Equatable, Decodable {
    public struct Plan: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let title: String
        public let sport: ServerValue<Sport>?
    }

    public let timezone: String
    public let units: Units
    public let deviations: [Deviation]
    public let session: SessionInfo
    public let events: [SessionEvent]
    public let plan: Plan?
    public let planBlocks: [LivePlanBlock]
    public let blocks: [SessionBlock]
    public let sets: [LoggedSet]
    public let performance: [UUID: ExercisePerformance]
    /// The latest finished note per exercise.
    public let exerciseNotes: [UUID: String]
    public let library: [PickerExercise]

    private enum CodingKeys: String, CodingKey {
        case timezone, units, deviations, session, events, plan, planBlocks, blocks, sets, performance
        case exerciseNotes, library
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        timezone = try values.decode(String.self, forKey: .timezone)
        units = try values.decode(Units.self, forKey: .units)
        deviations = try values.decode([Deviation].self, forKey: .deviations)
        session = try values.decode(SessionInfo.self, forKey: .session)
        events = try values.decode([SessionEvent].self, forKey: .events)
        plan = try values.decodeIfPresent(Plan.self, forKey: .plan)
        planBlocks = try values.decode([LivePlanBlock].self, forKey: .planBlocks)
        blocks = try values.decode([SessionBlock].self, forKey: .blocks)
        sets = try values.decode([LoggedSet].self, forKey: .sets)
        performance = try values.decodeByID(ExercisePerformance.self, forKey: .performance)
        exerciseNotes = try values.decodeByID(String.self, forKey: .exerciseNotes)
        library = try values.decode([PickerExercise].self, forKey: .library)
    }
}

public struct LiveCardioView: Sendable, Equatable, Decodable {
    public struct Plan: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let title: String
        public let sport: ServerValue<Sport>?
        public let plannedDurationS: Int?

        private enum CodingKeys: String, CodingKey {
            case id, title, sport
            case plannedDurationS = "planned_duration_s"
        }
    }

    public let timezone: String
    public let units: Units
    public let deviations: [Deviation]
    public let session: SessionInfo
    public let events: [SessionEvent]
    public let plan: Plan?
    public let steps: [CardioStep]
    public let results: CardioResults?
    public let movementNames: [UUID: String]
    /// Only for "other" workouts, else empty.
    public let library: [PickerExercise]

    private enum CodingKeys: String, CodingKey {
        case timezone, units, deviations, session, events, plan, steps, results, movementNames, library
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        timezone = try values.decode(String.self, forKey: .timezone)
        units = try values.decode(Units.self, forKey: .units)
        deviations = try values.decode([Deviation].self, forKey: .deviations)
        session = try values.decode(SessionInfo.self, forKey: .session)
        events = try values.decode([SessionEvent].self, forKey: .events)
        plan = try values.decodeIfPresent(Plan.self, forKey: .plan)
        steps = try values.decode([CardioStep].self, forKey: .steps)
        results = try values.decodeIfPresent(CardioResults.self, forKey: .results)
        movementNames = try values.decodeByID(String.self, forKey: .movementNames)
        library = try values.decode([PickerExercise].self, forKey: .library)
    }
}

/// A session in progress or paused.
public enum LiveSessionView: Sendable, Equatable {
    case strength(LiveStrengthView)
    case cardio(LiveCardioView)

    public var session: SessionInfo {
        switch self {
        case .strength(let view): view.session
        case .cardio(let view): view.session
        }
    }

    /// Nil without a plan.
    public var planTitle: String? {
        switch self {
        case .strength(let view): view.plan?.title
        case .cardio(let view): view.plan?.title
        }
    }
}
