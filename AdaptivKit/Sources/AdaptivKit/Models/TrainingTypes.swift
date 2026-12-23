import Foundation

// Shared types of adaptiv `docs/api.md` for history, activities, records and finished sessions.

/// The efforts the app keeps records for. Calculated by Adaptiv, not Garmin's records.
public enum EffortKey: String, Hashable, Sendable, CaseIterable {
    // Declared in the web app's display order (`EFFORTS`).
    case run1mi = "run_1mi"
    case run5k = "run_5k"
    case run10k = "run_10k"
    case runHalf = "run_half"
    case runMarathon = "run_marathon"
    case swim100m = "swim_100m"
    case swim200m = "swim_200m"
    case swim500m = "swim_500m"
    case swim1609m = "swim_1609m"
    case bike20k = "bike_20k"
    case bike40k = "bike_40k"
    case bikePower5min = "bike_power_5min"
    case bikePower20min = "bike_power_20min"
}

/// `oneRepMax`: heaviest single. `setVolume`: largest weight x reps in one set.
public enum StrengthKind: String, Hashable, Sendable, CaseIterable {
    case oneRepMax = "one_rep_max"
    case setVolume = "set_volume"
}

public struct NewCardioRecord: Sendable, Equatable, Decodable {
    public let key: ServerValue<EffortKey>
    /// Seconds (lower is better), except `bike_power_*`: watts (higher is better).
    public let value: Double
    /// Nil: the first result.
    public let previous: Double?
}

public struct Lift: Sendable, Equatable, Decodable {
    public let weightKg: Double
    public let reps: Int

    public init(weightKg: Double, reps: Int) {
        self.weightKg = weightKg
        self.reps = reps
    }
}

public struct StrengthBest: Sendable, Equatable, Decodable {
    public let exerciseId: UUID
    public let kind: ServerValue<StrengthKind>
    public let weightKg: Double
    public let reps: Int
    public let sessionId: UUID
    public let startedAt: Instant
}

public struct NewStrengthRecord: Sendable, Equatable, Decodable {
    public let exerciseId: UUID
    public let kind: ServerValue<StrengthKind>
    public let weightKg: Double
    public let reps: Int
    /// Nil: the first result.
    public let previous: Lift?
}

public struct PlainSet: Sendable, Equatable, Decodable {
    /// 0 is a failed attempt.
    public let reps: Int
    /// Nil: no added weight.
    public let weightKg: Double?
    public let rpe: Double?

    public init(reps: Int, weightKg: Double?, rpe: Double?) {
        self.reps = reps
        self.weightKg = weightKg
        self.rpe = rpe
    }

    private enum CodingKeys: String, CodingKey {
        case reps, rpe
        case weightKg = "weight_kg"
    }
}

public struct SessionBlock: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let exerciseId: UUID
    /// Nil: added during the session.
    public let plannedExerciseId: UUID?
    public let position: Int
    /// Blocks sharing a value form a superset.
    public let supersetId: UUID?
    public let notes: String?

    private enum CodingKeys: String, CodingKey {
        case id, position, notes
        case exerciseId = "exercise_id"
        case plannedExerciseId = "planned_exercise_id"
        case supersetId = "superset_id"
    }
}

public struct LoggedSet: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    /// The `SessionBlock`.
    public let sessionExerciseId: UUID
    public let exerciseId: UUID
    public let plannedExerciseId: UUID?
    public let plannedSetId: UUID?
    public let position: Int
    /// 0 is a failed attempt.
    public let reps: Int
    /// Nil: no added weight.
    public let weightKg: Double?
    public let rpe: Double?
    public let completedAt: Instant

    private enum CodingKeys: String, CodingKey {
        case id, position, reps, rpe
        case sessionExerciseId = "session_exercise_id"
        case exerciseId = "exercise_id"
        case plannedExerciseId = "planned_exercise_id"
        case plannedSetId = "planned_set_id"
        case weightKg = "weight_kg"
        case completedAt = "completed_at"
    }
}

/// Entered by hand on a cardio session.
public struct CardioResults: Sendable, Equatable, Codable {
    public let durationS: Int?
    public let distanceM: Double?
    public let avgHrBpm: Int?
    public let maxHrBpm: Int?
    public let avgPowerW: Int?
    public let avgCadence: Int?
    public let elevationGainM: Double?
    public let notes: String?

    public init(
        durationS: Int? = nil, distanceM: Double? = nil, avgHrBpm: Int? = nil, maxHrBpm: Int? = nil,
        avgPowerW: Int? = nil, avgCadence: Int? = nil, elevationGainM: Double? = nil, notes: String? = nil
    ) {
        self.durationS = durationS
        self.distanceM = distanceM
        self.avgHrBpm = avgHrBpm
        self.maxHrBpm = maxHrBpm
        self.avgPowerW = avgPowerW
        self.avgCadence = avgCadence
        self.elevationGainM = elevationGainM
        self.notes = notes
    }

    /// Every field is sent, `null` for one not entered: the write replaces them all.
    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(durationS, forKey: .durationS)
        try values.encode(distanceM, forKey: .distanceM)
        try values.encode(avgHrBpm, forKey: .avgHrBpm)
        try values.encode(maxHrBpm, forKey: .maxHrBpm)
        try values.encode(avgPowerW, forKey: .avgPowerW)
        try values.encode(avgCadence, forKey: .avgCadence)
        try values.encode(elevationGainM, forKey: .elevationGainM)
        try values.encode(notes, forKey: .notes)
    }

    private enum CodingKeys: String, CodingKey {
        case notes
        case durationS = "duration_s"
        case distanceM = "distance_m"
        case avgHrBpm = "avg_hr_bpm"
        case maxHrBpm = "max_hr_bpm"
        case avgPowerW = "avg_power_w"
        case avgCadence = "avg_cadence"
        case elevationGainM = "elevation_gain_m"
    }
}
