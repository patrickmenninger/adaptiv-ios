import Foundation

/// `GET /v1/views/settings` (`SettingsView` in api.md). It never holds a token or a secret.
public struct SettingsViewData: Sendable, Equatable, Decodable {
    public let profile: Profile
    /// Scopes a new coach token may have.
    public let coachScopes: [ServerValue<CoachScope>]
    /// Coach tokens, newest first.
    public let tokens: [CoachToken]
    public let weight: LatestWeight
}

/// A unit this build does not know fails the decode: showing numbers in a guessed unit would be wrong.
public struct Profile: Sendable, Equatable, Decodable {
    public let displayName: String?
    /// An IANA name, which this device may not know.
    public let timezone: String
    public let weightUnit: WeightUnit
    public let distanceUnit: DistanceUnit
    public let paceUnit: PaceUnit
    public let weekStart: WeekStart
    public let maxHrBpm: Int?
    public let ftpW: Int?
    public let cssSPer100m: Double?
    public let runThresholdPaceSPerKm: Double?
    public let coachAutoApplyEnabled: Bool
    public let coachNutritionEnabled: Bool
    public let coachWeeklyReviewEnabled: Bool
    /// The text as received: a save must quote it exactly (`SettingsBody.expectedUpdatedAt`).
    public let updatedAt: String

    private enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case timezone
        case weightUnit = "weight_unit"
        case distanceUnit = "distance_unit"
        case paceUnit = "pace_unit"
        case weekStart = "week_start"
        case maxHrBpm = "max_hr_bpm"
        case ftpW = "ftp_w"
        case cssSPer100m = "css_s_per_100m"
        case runThresholdPaceSPerKm = "run_threshold_pace_s_per_km"
        case coachAutoApplyEnabled = "coach_auto_apply_enabled"
        case coachNutritionEnabled = "coach_nutrition_enabled"
        case coachWeeklyReviewEnabled = "coach_weekly_review_enabled"
        case updatedAt = "updated_at"
    }
}

public struct CoachToken: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let label: String
    public let scopes: [ServerValue<CoachScope>]
    public let createdAt: Instant
    public let lastUsedAt: Instant?
    public let revokedAt: Instant?

    private enum CodingKeys: String, CodingKey {
        case id, label, scopes
        case createdAt = "created_at"
        case lastUsedAt = "last_used_at"
        case revokedAt = "revoked_at"
    }
}

/// The latest MyNetDiary weigh-in of the last month.
public struct LatestWeight: Sendable, Equatable, Decodable {
    public enum State: String, Hashable, Sendable {
        /// `unavailable` means the read failed, which is not "none".
        case ok, unavailable
    }

    public struct Entry: Sendable, Equatable, Decodable {
        public let date: CalendarDate
        public let kg: Double
    }

    public let state: ServerValue<State>
    public let latest: Entry?
}
