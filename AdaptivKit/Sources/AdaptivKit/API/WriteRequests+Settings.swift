import Foundation

// The bodies and results of the settings, coach token and Garmin writes, as in api.md.

/// `settings/update`: all settings at once, in stored units. Every field is sent, as `null` when nil.
public struct SettingsBody: Sendable, Equatable, Encodable {
    /// At most 100 characters; nil is none.
    public var displayName: String?
    /// An IANA name from the server's list.
    public var timezone: String
    public var weightUnit: WeightUnit
    public var distanceUnit: DistanceUnit
    public var paceUnit: PaceUnit
    public var weekStart: WeekStart
    public var maxHrBpm: Int?
    public var ftpW: Int?
    public var cssSPer100m: Double?
    public var runThresholdPaceSPerKm: Double?
    /// `Profile.updatedAt`, unchanged.
    public var expectedUpdatedAt: String

    public init(
        displayName: String?, timezone: String, weightUnit: WeightUnit, distanceUnit: DistanceUnit,
        paceUnit: PaceUnit, weekStart: WeekStart, maxHrBpm: Int?, ftpW: Int?, cssSPer100m: Double?,
        runThresholdPaceSPerKm: Double?, expectedUpdatedAt: String
    ) {
        self.displayName = displayName
        self.timezone = timezone
        self.weightUnit = weightUnit
        self.distanceUnit = distanceUnit
        self.paceUnit = paceUnit
        self.weekStart = weekStart
        self.maxHrBpm = maxHrBpm
        self.ftpW = ftpW
        self.cssSPer100m = cssSPer100m
        self.runThresholdPaceSPerKm = runThresholdPaceSPerKm
        self.expectedUpdatedAt = expectedUpdatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case timezone
        case displayName = "display_name"
        case weightUnit = "weight_unit"
        case distanceUnit = "distance_unit"
        case paceUnit = "pace_unit"
        case weekStart = "week_start"
        case maxHrBpm = "max_hr_bpm"
        case ftpW = "ftp_w"
        case cssSPer100m = "css_s_per_100m"
        case runThresholdPaceSPerKm = "run_threshold_pace_s_per_km"
        case expectedUpdatedAt = "expected_updated_at"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(displayName, forKey: .displayName)
        try values.encode(timezone, forKey: .timezone)
        try values.encode(weightUnit, forKey: .weightUnit)
        try values.encode(distanceUnit, forKey: .distanceUnit)
        try values.encode(paceUnit, forKey: .paceUnit)
        try values.encode(weekStart, forKey: .weekStart)
        try values.encode(maxHrBpm, forKey: .maxHrBpm)
        try values.encode(ftpW, forKey: .ftpW)
        try values.encode(cssSPer100m, forKey: .cssSPer100m)
        try values.encode(runThresholdPaceSPerKm, forKey: .runThresholdPaceSPerKm)
        try values.encode(expectedUpdatedAt, forKey: .expectedUpdatedAt)
    }
}

/// The body and the answer of the three coach switches.
public struct CoachSwitch: Sendable, Equatable, Codable {
    public var enabled: Bool

    public init(enabled: Bool) {
        self.enabled = enabled
    }
}

public struct CoachTokenBody: Sendable, Equatable, Encodable {
    /// 1 to 60 characters after trimming.
    public var label: String
    /// At least one.
    public var scopes: [CoachScope]

    public init(label: String, scopes: [CoachScope]) {
        self.label = label
        self.scopes = scopes
    }

    private enum CodingKeys: String, CodingKey {
        case label, scopes
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(label, forKey: .label)
        try values.encode(scopes.map(\.rawValue), forKey: .scopes)
    }
}

/// `integrations/garmin/key-expiry`, its body and its answer. Nil clears the date and is sent as `null`.
public struct KeyExpiryDate: Sendable, Equatable, Codable {
    public var keyExpiresOn: CalendarDate?

    public init(keyExpiresOn: CalendarDate?) {
        self.keyExpiresOn = keyExpiresOn
    }

    private enum CodingKeys: String, CodingKey {
        case keyExpiresOn = "key_expires_on"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(keyExpiresOn, forKey: .keyExpiresOn)
    }
}

public struct GarminSyncBody: Sendable, Equatable, Encodable {
    public enum Trigger: String, Sendable, Encodable {
        case manual
        /// When the last run did not succeed.
        case manualRetry = "manual_retry"
    }

    public var trigger: Trigger

    public init(trigger: Trigger) {
        self.trigger = trigger
    }
}

// MARK: - Results

public struct SettingsSaved: Sendable, Equatable, Decodable {
    /// The next `expected_updated_at`, as received.
    public let updatedAt: String

    private enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
    }
}

/// A new coach token. `token` is answered only this once, so it is shown and then dropped: it is not
/// `Encodable`, and descriptions and `dump` leave it out.
public struct CoachTokenCreated: Sendable, Decodable {
    public let id: UUID
    public let token: String
    public let label: String
    public let scopes: [ServerValue<CoachScope>]
}

extension CoachTokenCreated: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "CoachTokenCreated(id: \(id), token: redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: ["id": id]) }
}

public struct SyncNowResult: Sendable, Equatable, Decodable {
    public enum PartStatus: String, Hashable, Sendable {
        /// `skipped`: not run, after a Garmin rate limit.
        case succeeded, partial, failed, skipped
    }

    public let activities: ServerValue<PartStatus>
    public let wellness: ServerValue<PartStatus>
    public let files: ServerValue<PartStatus>
    /// The sentence the web app shows.
    public let summary: String
}
