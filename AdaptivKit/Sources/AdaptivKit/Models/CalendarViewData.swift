import Foundation

/// `GET /v1/views/calendar` (`CalendarRangeView` in api.md).
///
/// `done` holds Garmin activity values, so this type is never a `CacheableView` (rule P34-2).
public struct CalendarViewData: Sendable, Equatable, Decodable {
    public enum Mode: String, Hashable, Sendable {
        case week, month
    }

    public let view: ServerValue<Mode>
    public let date: CalendarDate
    public let today: CalendarDate
    public let timezone: String
    public let weekStart: WeekStart
    /// Inclusive. Days outside `from...to` are unknown, not empty.
    public let from: CalendarDate
    public let to: CalendarDate
    /// Ordered by date.
    public let entries: [CalendarEntry]
    public let activeSessionId: UUID?
    public let distanceUnit: DistanceUnit
    /// Month view only; nil in week view or if the read failed.
    public let insights: CalendarInsights?
    /// Garmin's nights by wake date (month view).
    public let nights: [CalendarDate: CalendarNight]
    /// Finished workouts, under both the planned workout's id and the session's id.
    public let done: [UUID: CalendarDone]
    /// The heat map's half year; month view only, and nil from a server that does not send it yet.
    public let training: CalendarTraining?

    private enum CodingKeys: String, CodingKey {
        case view, date, today, timezone, weekStart, from, to, entries, activeSessionId, distanceUnit
        case insights, nights, done, training
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        view = try values.decode(ServerValue<Mode>.self, forKey: .view)
        date = try values.decode(CalendarDate.self, forKey: .date)
        today = try values.decode(CalendarDate.self, forKey: .today)
        timezone = try values.decode(String.self, forKey: .timezone)
        weekStart = try values.decode(WeekStart.self, forKey: .weekStart)
        from = try values.decode(CalendarDate.self, forKey: .from)
        to = try values.decode(CalendarDate.self, forKey: .to)
        entries = try values.decode([CalendarEntry].self, forKey: .entries)
        activeSessionId = try values.decodeIfPresent(UUID.self, forKey: .activeSessionId)
        distanceUnit = try values.decode(DistanceUnit.self, forKey: .distanceUnit)
        training = try values.decodeIfPresent(CalendarTraining.self, forKey: .training)
        insights = try values.decodeIfPresent(CalendarInsights.self, forKey: .insights)

        var nights: [CalendarDate: CalendarNight] = [:]
        for (key, night) in try values.decode([String: CalendarNight].self, forKey: .nights) {
            guard let day = CalendarDate(key) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .nights, in: values, debugDescription: "A key is not a date")
            }
            nights[day] = night
        }
        self.nights = nights

        var done: [UUID: CalendarDone] = [:]
        for (key, info) in try values.decode([String: CalendarDone].self, forKey: .done) {
            guard let id = UUID(uuidString: key) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .done, in: values, debugDescription: "A key is not an id")
            }
            done[id] = info
        }
        self.done = done
    }
}

/// One thing on a day. A `type` this build does not know is kept apart, so that the rest still shows.
public enum CalendarEntry: Sendable, Equatable, Decodable {
    case planned(PlannedEntry)
    /// A session without a plan.
    case session(SessionEntry)
    case goalTarget(GoalTargetEntry)
    case milestone(MilestoneEntry)
    case unrecognized(type: String, date: CalendarDate?)

    public struct PlannedEntry: Sendable, Equatable, Identifiable, Decodable {
        public let date: CalendarDate
        public let id: UUID
        public let title: String
        public let kind: ServerValue<WorkoutKind>
        public let sport: ServerValue<Sport>?
        public let status: ServerValue<PlanStatus>
        public let rescheduled: Bool
        public let time: TimeOfDay?
        public let durationS: Int?
        public let adhoc: Bool
        public let replaced: Bool
        public let sessionId: UUID?
        /// "18 sets" or "4 × 8 min at 235 W", written by the server.
        public var detail: String?
    }

    public struct SessionEntry: Sendable, Equatable, Identifiable, Decodable {
        public let date: CalendarDate
        public let id: UUID
        public let kind: ServerValue<WorkoutKind>
        public let status: ServerValue<SessionStatus>
    }

    public struct GoalTargetEntry: Sendable, Equatable, Decodable {
        public let date: CalendarDate
        public let goalId: UUID
        public let name: String
    }

    public struct MilestoneEntry: Sendable, Equatable, Decodable {
        public let date: CalendarDate
        public let goalId: UUID
        public let name: String
        public let kind: ServerValue<MilestoneKind>
    }

    /// Nil only for an unknown type without a readable date.
    public var date: CalendarDate? {
        switch self {
        case .planned(let entry): entry.date
        case .session(let entry): entry.date
        case .goalTarget(let entry): entry.date
        case .milestone(let entry): entry.date
        case .unrecognized(_, let date): date
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type, date
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let type = try values.decode(String.self, forKey: .type)
        switch type {
        case "planned": self = .planned(try PlannedEntry(from: decoder))
        case "session": self = .session(try SessionEntry(from: decoder))
        case "goal_target": self = .goalTarget(try GoalTargetEntry(from: decoder))
        case "milestone": self = .milestone(try MilestoneEntry(from: decoder))
        default:
            // The date of an unknown type is only a hint, so one that cannot be read is dropped.
            self = .unrecognized(type: type, date: try? values.decode(CalendarDate.self, forKey: .date))
        }
    }
}

/// Garmin's values for the night ending on a date.
public struct CalendarNight: Sendable, Equatable, Decodable {
    public let sleepS: Double?
    public let sleepScore: Double?
    public let hrvMs: Double?
    public let bodyBattery: Double?
}

/// What is known about a finished workout.
public struct CalendarDone: Sendable, Equatable, Decodable {
    public let durationS: Double?
    public let distanceM: Double?
    public let avgHrBpm: Double?
    /// Garmin's type key.
    public let sport: String?
    /// The values come from a linked Garmin activity.
    public let garmin: Bool
}

/// Effort and consistency, estimated by the app's server.
public struct CalendarInsights: Sendable, Equatable, Decodable {
    public struct Effort: Sendable, Equatable, Decodable {
        public struct Day: Sendable, Equatable, Decodable {
            public enum Kind: String, Hashable, Sendable {
                case rest, unscored, scored
            }

            /// How many workouts were scored by each method.
            public struct Tiers: Sendable, Equatable, Decodable {
                public let power: Int
                public let hrReserve: Int
                public let rpe: Int
                public let none: Int

                private enum CodingKeys: String, CodingKey {
                    case power, rpe, none
                    case hrReserve = "hr_reserve"
                }
            }

            public let date: CalendarDate
            public let kind: ServerValue<Kind>
            public let score: Double?
            /// 1 to 4.
            public let level: Int?
            public let doneCount: Int
            public let tiers: Tiers
        }

        public struct Scale: Sendable, Equatable, Decodable {
            public enum Kind: String, Hashable, Sendable {
                case percentile, fixed
            }

            public let kind: ServerValue<Kind>
            /// Only for `percentile`.
            public let low: Double?
            public let high: Double?
            public let scoredDays: Int
        }

        public let days: [Day]
        public let scale: Scale
    }

    public struct Consistency: Sendable, Equatable, Decodable {
        public struct Day: Sendable, Equatable, Decodable {
            public enum State: String, Hashable, Sendable {
                case rest, planned, done, missed, partial
            }

            public let date: CalendarDate
            public let state: ServerValue<State>
            public let due: Int
            public let done: Int
        }

        public struct Week: Sendable, Equatable, Decodable {
            public let start: CalendarDate
            public let days: [Day]
            public let due: Int
            public let done: Int
            /// 0 to 1.
            public let rate: Double?
            public let onPlan: Bool?
            public let isCurrent: Bool
        }

        public let from: CalendarDate
        public let to: CalendarDate
        public let weeks: [Week]
        /// A fraction, 0 to 1. (api.md says 0 to 100; the server sends done / due.)
        public let percent: Double?
        public let doneTotal: Int
        public let dueTotal: Int
        public let streakWeeks: Int
        /// The streak is at least this long.
        public let streakCapped: Bool
    }

    public let from: CalendarDate
    public let to: CalendarDate
    public let effort: Effort
    public let consistency: Consistency
}
