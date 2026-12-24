import Foundation

/// `GET /v1/views/home` (`HomeView` in api.md). Numbers are in stored units.
///
/// `night`, `garminSyncedAt` and the other optional fields are nil both when the server sends `null`
/// and when it leaves the field out; no screen needs to tell those apart.
public struct HomeViewData: Sendable, Equatable, Decodable {
    public let today: CalendarDate
    public let timezone: String
    public let weekStart: WeekStart
    public let distanceUnit: DistanceUnit
    public let displayName: String?
    /// Garmin key warning.
    public let keyNotice: KeyNotice?
    /// Nil means the read failed ("unavailable"), which is not `RecoveryCard.noData`.
    public let recovery: RecoveryCard?
    /// Only when recovery is `ok`.
    public let night: HomeNight?
    /// The last successful Garmin sync.
    public let garminSyncedAt: Instant?
    public let todays: [HomeWorkout]
    public let underway: Int?
    public let replaceable: [ReplaceableWorkout]
    public let generalNote: NoteMark?
    public let activeSessionId: UUID?
    public let volume: WeekVolume
    public let volumePlannedM: PlannedDistances?
    public let goal: HomeGoal?
    public let otherGoals: Int
}

public struct KeyNotice: Sendable, Equatable, Decodable {
    public enum State: String, Hashable, Sendable {
        case soon, expired
        case authError = "auth_error"
    }

    public let state: ServerValue<State>
    public let message: String
}

/// The recovery card. An unknown state is kept apart so that it cannot be shown as data or as "no data".
public enum RecoveryCard: Sendable, Equatable, Decodable {
    case noData
    case ok(RecoveryReading)
    /// The newest night is older than yesterday; the server sends the values as null.
    case stale(RecoveryReading)
    case unrecognized(String)

    private enum CodingKeys: String, CodingKey {
        case state
    }

    public init(from decoder: any Decoder) throws {
        let state = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .state)
        switch state {
        case "no_data": self = .noData
        case "ok": self = .ok(try RecoveryReading(from: decoder))
        case "stale": self = .stale(try RecoveryReading(from: decoder))
        default: self = .unrecognized(state)
        }
    }
}

public struct RecoveryReading: Sendable, Equatable, Decodable {
    public struct SleepScore: Sendable, Equatable, Decodable {
        /// Garmin's score.
        public let value: Double
        /// Garmin's word, such as "good".
        public let qualifier: String?
    }

    /// Percent against the day before, calculated by the app's server.
    public struct Changes: Sendable, Equatable, Decodable {
        public let sleep: Double?
        public let hrv: Double?
        public let bodyBattery: Double?
    }

    public let wakeDate: CalendarDate
    public let sleepScore: SleepScore?
    /// Garmin's status, as text.
    public let hrvStatus: String?
    public let sleepDurationS: Double?
    public let hrvMs: Double?
    public let bodyBatteryAtWake: Double?
    public let lastDataDate: CalendarDate
    public let changes: Changes

    private enum CodingKeys: String, CodingKey {
        case wakeDate, sleepScore, hrvStatus, bodyBatteryAtWake, lastDataDate, changes
        case sleepDurationS = "sleepDuration_s"
        case hrvMs = "hrv_ms"
    }
}

public struct HomeNight: Sendable, Equatable, Decodable {
    public struct Sleep: Sendable, Equatable, Decodable {
        /// Already formatted 12-hour clock text where the sleeper was.
        public struct Times: Sendable, Equatable, Decodable {
            public let bed: String
            public let wake: String
        }

        public struct Stages: Sendable, Equatable, Decodable {
            public let deepS: Double?
            public let lightS: Double?
            public let remS: Double?
            public let awakeS: Double?
        }

        public let totalS: Double?
        /// Against the average of the previous 7 nights.
        public let deltaS: Double?
        public let times: Times?
        public let stages: Stages
    }

    /// 7 values each, oldest first, ending on `wakeDate`. A missing day is nil.
    public struct Series: Sendable, Equatable, Decodable {
        public let hrv: [Double?]
        public let battery: [Double?]
        public let rhr: [Double?]
        public let stress: [Double?]
    }

    /// Garmin's balanced range, in ms.
    public struct Baseline: Sendable, Equatable, Decodable {
        public let low: Double
        public let high: Double
    }

    public struct Stress: Sendable, Equatable, Decodable {
        public let value: Double
        public let date: CalendarDate
    }

    public let wakeDate: CalendarDate
    public let sleep: Sleep?
    public let series: Series
    public let hrvBaseline: Baseline?
    public let batteryHigh: Double?
    /// An average the server calculated, in bpm.
    public let rhrAvg7: Double?
    public let stress: Stress?
}

public struct NoteMark: Sendable, Equatable, Decodable {
    public let count: Int
    public let top: ServerValue<Severity>
}

public struct HomeWorkout: Sendable, Equatable, Identifiable, Decodable {
    /// One part of the bar of a planned cardio workout.
    public struct StripPart: Sendable, Equatable, Decodable {
        public enum Kind: String, Hashable, Sendable {
            case warmup, cooldown, work, recover, other
        }

        public let kind: ServerValue<Kind>
        public let seconds: Double
    }

    public struct Progress: Sendable, Equatable, Decodable {
        public let done: Int
        public let total: Int
    }

    /// The planned workout.
    public let id: UUID
    public let title: String
    public let scheduledTime: TimeOfDay?
    public let plannedDurationS: Int?
    public let kind: ServerValue<WorkoutKind>
    public let sport: ServerValue<Sport>?
    public let status: ServerValue<PlanStatus>
    public let replaced: Bool
    /// Started without being planned.
    public let adhoc: Bool
    public let sessionId: UUID?
    public let note: NoteMark?
    public let exerciseCount: Int?
    /// Nil if any step is by time or open.
    public let plannedDistanceM: Double?
    public let exerciseNames: [String]?
    /// Set only while the session is running.
    public let startedAt: Instant?
    public let exercisesDone: Progress?
    public let strip: [StripPart]?
    /// "18 sets" or "4 × 8 min at 235 W", written by the server.
    public let detail: String?
}

public struct ReplaceableWorkout: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let title: String
}

/// This week's volume, calculated by the server.
public struct WeekVolume: Sendable, Equatable, Decodable {
    public struct SportVolume: Sendable, Equatable, Decodable {
        public let distanceM: Double?
        public let done: Int
        public let planned: Int
    }

    public struct Strength: Sendable, Equatable, Decodable {
        public let done: Int
        public let planned: Int
    }

    public let run: SportVolume
    public let bike: SportVolume
    public let swim: SportVolume
    public let strength: Strength
}

/// Nil for a sport unless every workout of it has a distance.
public struct PlannedDistances: Sendable, Equatable, Decodable {
    public let run: Double?
    public let bike: Double?
    public let swim: Double?
}

public struct HomeGoal: Sendable, Equatable, Identifiable, Decodable {
    public struct Progress: Sendable, Equatable, Decodable {
        public let daysToTarget: Int?
        public let milestonesTotal: Int
        public let milestonesPast: Int
    }

    public struct Milestone: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let name: String
        public let date: CalendarDate
        public let kind: ServerValue<MilestoneKind>
    }

    /// `src` is a path on the web app's origin, not on the API.
    public struct Picture: Sendable, Equatable, Decodable {
        public let src: String
        public let alt: String
    }

    /// Planned hours per week of the coaching plan.
    public struct Phases: Sendable, Equatable, Decodable {
        public struct Week: Sendable, Equatable, Decodable {
            public enum State: String, Hashable, Sendable {
                case past, current, future
            }

            public let weekStart: CalendarDate
            public let hours: Double?
            public let state: ServerValue<State>
        }

        public struct Group: Sendable, Equatable, Decodable {
            public let key: String
            public let label: String
            public let weeks: [Week]
        }

        public let groups: [Group]
        public let maxHours: Double
    }

    public let id: UUID
    public let name: String
    public let goalType: ServerValue<GoalType>
    public let priority: ServerValue<GoalRole>
    public let targetDate: CalendarDate?
    public let progress: Progress
    public let milestones: [Milestone]
    public let image: Picture
    /// Already in the display unit, such as "90 km".
    public let distanceLabel: String?
    public let phases: Phases?
}
