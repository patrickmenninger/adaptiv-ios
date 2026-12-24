import Foundation

/// `GET /v1/views/sessions/:id` (`SessionView` in api.md): one of four shapes, chosen by `mode`.
///
/// `activity` and `samples` are Garmin activity data, so never a `CacheableView` (rule P34-2).
public enum SessionViewData: Sendable, Equatable, Decodable {
    case finishedStrength(FinishedStrengthView)
    case finishedCardio(FinishedCardioView)
    /// A session in progress or paused.
    case live(LiveSessionView)

    private enum CodingKeys: String, CodingKey {
        case mode
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let mode = try values.decode(String.self, forKey: .mode)
        switch mode {
        case "finished_strength": self = .finishedStrength(try FinishedStrengthView(from: decoder))
        case "finished_cardio": self = .finishedCardio(try FinishedCardioView(from: decoder))
        case "live_strength": self = .live(.strength(try LiveStrengthView(from: decoder)))
        case "live_cardio": self = .live(.cardio(try LiveCardioView(from: decoder)))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .mode, in: values, debugDescription: "Unknown session mode")
        }
    }
}

public struct SessionInfo: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let plannedWorkoutId: UUID?
    public let kind: ServerValue<WorkoutKind>
    public let source: ServerValue<SessionSource>
    public let status: ServerValue<SessionStatus>
    public let statusReason: String?
    public let startedAt: Instant
    public let endedAt: Instant?
    public let activeDurationS: Int?
    public let planRevisionUsed: Int?
    /// 1 to 10.
    public let perceivedEffortRpe: Double?
    /// 1 to 5.
    public let feeling: Int?
    public let fatigue: Int?
    /// 0 to 5.
    public let painLevel: Int?
    public let notes: String?

    private enum CodingKeys: String, CodingKey {
        case id, kind, source, status, feeling, fatigue, notes
        case plannedWorkoutId = "planned_workout_id"
        case statusReason = "status_reason"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case activeDurationS = "active_duration_s"
        case planRevisionUsed = "plan_revision_used"
        case perceivedEffortRpe = "perceived_effort_rpe"
        case painLevel = "pain_level"
    }
}

/// The plan as it is today.
public struct PlanNow: Sendable, Equatable, Identifiable, Decodable {
    public struct Exercise: Sendable, Equatable, Identifiable, Decodable {
        public struct SetRef: Sendable, Equatable, Identifiable, Decodable {
            public let id: UUID
        }

        public let id: UUID
        public let exerciseId: UUID
        public let plannedSets: [SetRef]

        private enum CodingKeys: String, CodingKey {
            case id
            case exerciseId = "exercise_id"
            case plannedSets = "planned_sets"
        }
    }

    public let id: UUID
    public let title: String
    public let sport: ServerValue<Sport>?
    public let templateId: UUID?
    public let plannedExercises: [Exercise]

    private enum CodingKeys: String, CodingKey {
        case id, title, sport
        case templateId = "template_id"
        case plannedExercises = "planned_exercises"
    }
}

/// A cardio step of a plan or of what was done (`PlanAtStep` and `DoneStep` in api.md).
public struct SessionStep: Sendable, Equatable, Identifiable, Decodable {
    /// Not always a UUID: an added step has an id made by the app.
    public let id: String
    public let parentStepId: String?
    /// Only on done steps that were edited.
    public let position: Int?
    public let stepType: ServerValue<StepType>
    public let repeatCount: Int?
    public let durationS: Int?
    public let distanceM: Double?
    public let targets: [CardioTarget]
    public let notes: String?
    public let exerciseId: UUID?

    private enum CodingKeys: String, CodingKey {
        case id, position, targets, notes
        case parentStepId = "parent_step_id"
        case stepType = "step_type"
        case repeatCount = "repeat_count"
        case durationS = "duration_s"
        case distanceM = "distance_m"
        case exerciseId = "exercise_id"
    }
}

/// The plan as it was when the session ran.
public struct PlanAt: Sendable, Equatable, Decodable {
    public enum Source: String, Hashable, Sendable {
        case current, snapshot
    }

    public struct Workout: Sendable, Equatable, Decodable {
        public struct Exercise: Sendable, Equatable, Identifiable, Decodable {
            public struct PlanSet: Sendable, Equatable, Identifiable, Decodable {
                public let id: UUID
                public let reps: Int?
                public let repsMax: Int?
                public let weightKg: Double?
                public let rpe: Double?

                private enum CodingKeys: String, CodingKey {
                    case id, reps, rpe
                    case repsMax = "reps_max"
                    case weightKg = "weight_kg"
                }
            }

            public let id: UUID
            public let exerciseId: UUID
            public let restS: Int?
            public let sets: [PlanSet]

            private enum CodingKeys: String, CodingKey {
                case id, sets
                case exerciseId = "exercise_id"
                case restS = "rest_s"
            }
        }

        public let revision: Int
        public let plannedDurationS: Int?
        public let exercises: [Exercise]
        public let steps: [SessionStep]

        private enum CodingKeys: String, CodingKey {
            case revision, exercises, steps
            case plannedDurationS = "planned_duration_s"
        }
    }

    public let source: ServerValue<Source>
    public let workout: Workout
}

/// Plan against actual for one exercise (app-calculated).
public struct ComparisonCard: Sendable, Equatable, Identifiable, Decodable {
    public struct Row: Sendable, Equatable, Decodable {
        public enum Status: String, Hashable, Sendable {
            case done, removed
            case notLogged = "not_logged"
            case extra
        }

        public struct Planned: Sendable, Equatable, Decodable {
            public let reps: Int?
            public let repsMax: Int?
            public let weightKg: Double?
            public let rpe: Double?

            private enum CodingKeys: String, CodingKey {
                case reps, rpe
                case repsMax = "reps_max"
                case weightKg = "weight_kg"
            }
        }

        public let planned: Planned?
        public let actual: PlainSet?
        public let status: ServerValue<Status>
        public let reason: String?
    }

    public let key: String
    public let exerciseId: UUID
    public let plannedExerciseId: UUID?
    public let planned: Bool
    public let removed: Bool
    public let removedReason: String?
    /// Exercise ids.
    public let replacedBy: UUID?
    public let replaces: UUID?
    public let rows: [Row]

    public var id: String { key }

    private enum CodingKeys: String, CodingKey {
        case key, planned, removed, replaces, rows
        case exerciseId = "exercise_id"
        case plannedExerciseId = "planned_exercise_id"
        case removedReason = "removed_reason"
        case replacedBy = "replaced_by"
    }
}

public struct FinishedStrengthView: Sendable, Equatable, Decodable {
    public struct Comparison: Sendable, Equatable, Decodable {
        public let cards: [ComparisonCard]
    }

    /// App-calculated.
    public struct Totals: Sendable, Equatable, Decodable {
        public struct ByExercise: Sendable, Equatable, Decodable {
            public let exerciseId: UUID
            public let sets: Int
            public let reps: Int
            public let volumeKg: Double?

            private enum CodingKeys: String, CodingKey {
                case sets, reps
                case exerciseId = "exercise_id"
                case volumeKg = "volume_kg"
            }
        }

        public let exercisesDone: Int
        /// Nil: no set has a weight.
        public let volumeKg: Double?
        public let byExercise: [ByExercise]

        private enum CodingKeys: String, CodingKey {
            case exercisesDone = "exercises_done"
            case volumeKg = "volume_kg"
            case byExercise = "by_exercise"
        }
    }

    /// Sets per muscle, app-calculated.
    public struct Muscles: Sendable, Equatable, Decodable {
        public struct Row: Sendable, Equatable, Decodable {
            public let muscle: ServerValue<Muscle>
            public let primarySets: Int
            public let secondarySets: Int
            public let weighted: Double
        }

        public let rows: [Row]
        /// Names of exercises without muscle data.
        public let unknown: [String]
        public let empty: Bool
    }

    public let timezone: String
    public let units: Units
    public let deviations: [Deviation]
    public let session: SessionInfo
    public let plan: PlanNow?
    public let planAt: PlanAt?
    public let exercises: [PlanExercise]
    public let linkStatus: ServerValue<LinkedActivity.Status>?
    public let activity: GarminActivity?
    public let samples: ActivitySamples?
    public let recommendations: [Recommendation]
    /// Empty for a Garmin session.
    public let blocks: [SessionBlock]
    public let sets: [LoggedSet]
    /// Nil without `planAt` or for a Garmin session.
    public let comparison: Comparison?
    /// Nil for a Garmin session.
    public let totals: Totals?
    public let muscles: Muscles
    /// App-calculated; nil: could not be read.
    public let newRecords: [NewStrengthRecord]?
    /// Against earlier sessions of the same workout, oldest first and this one last. Nil: could not be read.
    public let insights: Insights?

    public struct Insights: Sendable, Equatable, Decodable {
        public struct Volume: Sendable, Equatable, Decodable {
            public let date: CalendarDate
            public let volumeKg: Double
        }

        public let volumes: [Volume]
    }
}

/// A value and where it came from.
public struct PickedValue: Sendable, Equatable, Decodable {
    public enum Source: String, Hashable, Sendable {
        case garmin = "Garmin"
        case logged
    }

    public let value: Double
    public let from: ServerValue<Source>
}

/// Seconds per km.
public struct PaceRange: Sendable, Equatable, Decodable {
    public let low: Double
    public let high: Double
}

/// Garmin laps matched to planned work steps (app-calculated).
public enum RepsResult: Sendable, Equatable, Decodable {
    public enum How: String, Hashable, Sendable {
        case intensity, order
    }

    public struct Rep: Sendable, Equatable, Decodable {
        public let n: Int
        public let lapIndex: Int
        public let paceSPerKm: Double?
        public let hrBpm: Double?
        public let target: PaceRange?
        public let miss: Bool?
    }

    public struct Matched: Sendable, Equatable, Decodable {
        public let how: ServerValue<How>
        public let reps: [Rep]
        /// The common target, when every rep has the same one.
        public let targetLabel: PaceRange?
        /// Seconds per km.
        public let fastestPace: Double?
    }

    /// Nothing to show (`none`).
    case nothing
    case notRead
    case noMatch
    case matched(Matched)
    /// A status this build does not know.
    case unknown(String)

    private enum CodingKeys: String, CodingKey {
        case status
    }

    public init(from decoder: any Decoder) throws {
        let status = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .status)
        switch status {
        case "none": self = .nothing
        case "not-read": self = .notRead
        case "no-match": self = .noMatch
        case "matched": self = .matched(try Matched(from: decoder))
        default: self = .unknown(status)
        }
    }
}

public struct FinishedCardioView: Sendable, Equatable, Decodable {
    public enum PaceFlag: String, Hashable, Sendable {
        case notLinked = "not_linked"
        case notConfirmed = "not_confirmed"
        case noSamples = "no_samples"
    }

    /// The steps the session was done with.
    public struct DoneSteps: Sendable, Equatable, Decodable {
        public let steps: [SessionStep]
        public let edited: Bool
    }

    /// Confirmed Garmin values first, else entered ones.
    public struct Actuals: Sendable, Equatable, Decodable {
        public struct Pace: Sendable, Equatable, Decodable {
            /// Already for the pace unit.
            public let seconds: Double
            /// "km", "mi" or "100 m".
            public let per: String
        }

        /// Metres.
        public let distance: PickedValue?
        /// Seconds.
        public let time: PickedValue?
        /// bpm.
        public let hr: PickedValue?
        public let pace: Pace?
    }

    public struct PacePoint: Sendable, Equatable, Decodable {
        /// Across the chart's width, 0 to 1.
        public let t: Double
        /// 0 (bottom) to 1, higher is faster.
        public let y: Double
        /// The pace itself; nil from a server that does not send it yet.
        public let paceSPerKm: Double?
    }

    public let timezone: String
    public let units: Units
    public let deviations: [Deviation]
    public let session: SessionInfo
    public let plan: PlanNow?
    public let planAt: PlanAt?
    public let exercises: [PlanExercise]
    public let linkStatus: ServerValue<LinkedActivity.Status>?
    public let activity: GarminActivity?
    public let samples: ActivitySamples?
    public let recommendations: [Recommendation]
    public let results: CardioResults?
    public let doneSteps: DoneSteps
    public let actuals: Actuals
    /// App-calculated chart line.
    public let paceLine: [PacePoint]?
    /// Why `paceLine` is nil.
    public let paceFlag: ServerValue<PaceFlag>?
    public let reps: RepsResult
    /// App-calculated; nil: could not be read.
    public let newRecords: [NewCardioRecord]?
    /// Against earlier sessions, oldest first and this one last. Nil: could not be read.
    public let insights: Insights?

    public struct Insights: Sendable, Equatable, Decodable {
        /// Averages of the efforts, from Garmin's laps, else of the whole session.
        public struct Effort: Sendable, Equatable, Decodable {
            public let date: CalendarDate
            public let paceSPerKm: Double?
            public let powerW: Double?
            public let hrBpm: Double?
        }

        public struct Week: Sendable, Equatable, Decodable {
            public let weekStart: CalendarDate
            public let distanceM: Double
        }

        public struct Best: Sendable, Equatable, Decodable {
            public let key: ServerValue<EffortKey>
            public let value: Double
            public let best: Double
            public let isNew: Bool
        }

        public let efforts: [Effort]
        public let weeks: [Week]
        public let best: [Best]
    }
}
