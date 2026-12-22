import Foundation

/// `GET /v1/views/activities` (`ActivitiesView` in api.md): imported Garmin activities, newest first.
///
/// Garmin activity data, so never a `CacheableView` (rule P34-2).
public struct ActivitiesViewData: Sendable, Equatable, Decodable {
    public struct Row: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let startTime: Instant
        /// Garmin's type key.
        public let sport: String?
        public let durationS: Double?
        public let distanceM: Double?
        public let avgHrBpm: Double?
        /// Garmin's activity name.
        public let name: String?

        private enum CodingKeys: String, CodingKey {
            case id, sport, name
            case startTime = "start_time"
            case durationS = "duration_s"
            case distanceM = "distance_m"
            case avgHrBpm = "avg_hr_bpm"
        }
    }

    public let rows: [Row]
    /// Passed back unchanged for the next, older page.
    public let nextCursor: String?
    public let timezone: String
    public let distanceUnit: DistanceUnit
}

/// `GET /v1/views/activities/:id` (`ActivityView` in api.md).
///
/// Garmin activity data, so never a `CacheableView` (rule P34-2).
public struct ActivityViewData: Sendable, Equatable, Decodable {
    public struct DisplayUnits: Sendable, Equatable, Decodable {
        public let distance: DistanceUnit
        public let pace: PaceUnit
    }

    /// What the manual link picker may offer.
    public struct Candidates: Sendable, Equatable, Decodable {
        public struct Session: Sendable, Equatable, Identifiable, Decodable {
            public let id: UUID
            public let kind: ServerValue<WorkoutKind>
            public let sport: ServerValue<Sport>?
            public let title: String
            public let startedAt: Instant
            public let endedAt: Instant?
            public let localDate: CalendarDate
            public let plannedWorkoutId: UUID?

            private enum CodingKeys: String, CodingKey {
                case id, kind, sport, title
                case startedAt = "started_at"
                case endedAt = "ended_at"
                case localDate = "local_date"
                case plannedWorkoutId = "planned_workout_id"
            }
        }

        public struct Plan: Sendable, Equatable, Identifiable, Decodable {
            public let id: UUID
            public let kind: ServerValue<WorkoutKind>
            public let sport: ServerValue<Sport>?
            public let title: String
            public let scheduledDate: CalendarDate
            public let scheduledTime: TimeOfDay?

            private enum CodingKeys: String, CodingKey {
                case id, kind, sport, title
                case scheduledDate = "scheduled_date"
                case scheduledTime = "scheduled_time"
            }
        }

        public let sessions: [Session]
        public let plans: [Plan]
    }

    public let timezone: String
    public let units: DisplayUnits
    public let name: String?
    public let activity: GarminActivity
    public let samples: ActivitySamples?
    /// A rejected link included.
    public let link: ActivityLink?
    public let candidates: Candidates
    /// Workouts still planned that day.
    public let replaceOptions: [ReviewOption]
    /// Marked "not a workout".
    public let dismissed: Bool
    /// App-calculated. Empty: none set; nil: could not be read.
    public let newRecords: [NewCardioRecord]?
}

public struct ActivityLink: Sendable, Equatable, Identifiable, Decodable {
    public enum Status: String, Hashable, Sendable {
        case suggested, confirmed, rejected
    }

    public enum LinkSource: String, Hashable, Sendable {
        case auto, manual
    }

    public struct Session: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let startedAt: Instant
        public let title: String
        public let source: ServerValue<SessionSource>

        private enum CodingKeys: String, CodingKey {
            case id, title, source
            case startedAt = "started_at"
        }
    }

    public struct Plan: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let title: String
        public let scheduledDate: CalendarDate
        public let origin: ServerValue<Origin>

        private enum CodingKeys: String, CodingKey {
            case id, title, origin
            case scheduledDate = "scheduled_date"
        }
    }

    public let id: UUID
    public let status: ServerValue<Status>
    public let linkSource: ServerValue<LinkSource>
    /// 0 to 1.
    public let matchScore: Double?
    /// The sync linked it itself.
    public let linkedBySync: Bool
    public let session: Session?
    public let plan: Plan?

    private enum CodingKeys: String, CodingKey {
        case id, status, session, plan
        case linkSource = "link_source"
        case matchScore = "match_score"
        case linkedBySync = "linked_by_sync"
    }
}

/// A stored Garmin activity (`Activity` in api.md; not `Activity`, which ActivityKit takes).
/// Every value is Garmin's.
public struct GarminActivity: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let provider: String
    public let providerActivityId: String
    public let rawRecordId: UUID
    /// Garmin's type key.
    public let sport: String?
    public let startTime: Instant
    public let localDate: CalendarDate
    public let durationS: Double?
    public let movingDurationS: Double?
    /// Garmin reports 0, not nil, for strength and HIIT.
    public let distanceM: Double?
    public let avgHrBpm: Double?
    public let maxHrBpm: Double?
    public let avgPowerW: Double?
    public let normalizedPowerW: Double?
    public let avgCadence: Double?
    public let avgSpeedMps: Double?
    public let elevationGainM: Double?
    public let elevationLossM: Double?
    public let caloriesKcal: Double?
    /// Garmin training effect, 0 to 5.
    public let aerobicTe: Double?
    public let anaerobicTe: Double?
    public let trainingLoad: Double?
    public let extraMetrics: ActivityExtras
    public let createdAt: Instant
    public let updatedAt: Instant

    private enum CodingKeys: String, CodingKey {
        case id, provider, sport
        case providerActivityId = "provider_activity_id"
        case rawRecordId = "raw_record_id"
        case startTime = "start_time"
        case localDate = "local_date"
        case durationS = "duration_s"
        case movingDurationS = "moving_duration_s"
        case distanceM = "distance_m"
        case avgHrBpm = "avg_hr_bpm"
        case maxHrBpm = "max_hr_bpm"
        case avgPowerW = "avg_power_w"
        case normalizedPowerW = "normalized_power_w"
        case avgCadence = "avg_cadence"
        case avgSpeedMps = "avg_speed_mps"
        case elevationGainM = "elevation_gain_m"
        case elevationLossM = "elevation_loss_m"
        case caloriesKcal = "calories_kcal"
        case aerobicTe = "aerobic_te"
        case anaerobicTe = "anaerobic_te"
        case trainingLoad = "training_load"
        case extraMetrics = "extra_metrics"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

/// The only Garmin extra metrics that are sent. Every key may be absent, and one of another shape
/// is left out rather than failing the activity.
public struct ActivityExtras: Sendable, Equatable, Decodable {
    /// An entry of Garmin's strength-set summary, which is passed on as received.
    public struct ExerciseSet: Sendable, Equatable, Decodable {
        public let category: String?
        public let reps: Double?
        public let sets: Double?

        private enum CodingKeys: String, CodingKey {
            case category, reps, sets
        }

        public init(from decoder: any Decoder) throws {
            let values = try? decoder.container(keyedBy: CodingKeys.self)
            category = try? values?.decode(String.self, forKey: .category)
            reps = try? values?.decode(Double.self, forKey: .reps)
            sets = try? values?.decode(Double.self, forKey: .sets)
        }
    }

    public let activityName: String?
    /// Which Garmin field `avgCadence` came from (steps/min for runs, rev/min for rides).
    public let avgCadenceField: String?
    public let summarizedExerciseSets: [ExerciseSet]?
    /// Seconds in heart-rate zones 1 to 5, in that order; always five, nil where Garmin gave none.
    public let hrTimeInZones: [Double?]

    private enum CodingKeys: String, CodingKey {
        case activityName, summarizedExerciseSets
        case avgCadenceField = "avg_cadence_field"
        case zone1 = "hrTimeInZone_1"
        case zone2 = "hrTimeInZone_2"
        case zone3 = "hrTimeInZone_3"
        case zone4 = "hrTimeInZone_4"
        case zone5 = "hrTimeInZone_5"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        activityName = try? values.decode(String.self, forKey: .activityName)
        avgCadenceField = try? values.decode(String.self, forKey: .avgCadenceField)
        summarizedExerciseSets = try? values.decode([ExerciseSet].self, forKey: .summarizedExerciseSets)
        hrTimeInZones = [CodingKeys.zone1, .zone2, .zone3, .zone4, .zone5].map {
            try? values.decode(Double.self, forKey: $0)
        }
    }
}

public struct ActivityLap: Sendable, Equatable, Decodable {
    public let index: Int
    public let start: Instant?
    public let elapsedS: Double?
    public let timerS: Double?
    public let distanceM: Double?
    public let avgSpeedMps: Double?
    public let avgHrBpm: Double?
    public let maxHrBpm: Double?
    public let avgPowerW: Double?
    /// FIT lap trigger, e.g. "manual", "distance".
    public let trigger: String?
    /// FIT intensity, e.g. "active", "rest".
    public let intensity: String?
}

/// Parallel arrays: index i of each belongs to `t[i]`. A nil is a gap, never 0.
public struct ActivitySamples: Sendable, Equatable, Decodable {
    /// Seconds from the start.
    public let t: [Double]
    public let hrBpm: [Double?]
    public let powerW: [Double?]
    /// rpm; per leg for running.
    public let cadence: [Double?]
    public let speedMps: [Double?]
    public let altitudeM: [Double?]
    /// Degrees; `lat` and `lon` are both there or both absent.
    public let lat: [Double?]?
    public let lon: [Double?]?
    /// Nil: laps not read. Empty: the file has none.
    public let laps: [ActivityLap]?

    private enum CodingKeys: String, CodingKey {
        case cadence, lat, lon, laps
        case t = "t_s"
        case hrBpm = "hr_bpm"
        case powerW = "power_w"
        case speedMps = "speed_mps"
        case altitudeM = "altitude_m"
    }
}
