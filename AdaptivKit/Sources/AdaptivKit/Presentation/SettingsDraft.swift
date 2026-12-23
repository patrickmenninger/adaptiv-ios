import Foundation

/// The fields of the settings form, in the order they are shown.
public enum SettingsField: String, Sendable, Hashable, CaseIterable {
    case displayName = "display_name"
    case timezone
    case weekStart = "week_start"
    case weightUnit = "weight_unit"
    case distanceUnit = "distance_unit"
    case paceUnit = "pace_unit"
    case maxHr = "max_hr_bpm"
    case ftp = "ftp_w"
    case css = "css_s_per_100m"
    case thresholdPace = "run_threshold_pace_s_per_km"
}

/// What the form holds, as typed and chosen.
public struct SettingsFields: Sendable, Equatable {
    public var displayName: String
    public var timezone: String
    public var weekStart: WeekStart
    public var weightUnit: WeightUnit
    public var distanceUnit: DistanceUnit
    public var paceUnit: PaceUnit
    public var maxHr: String
    public var ftp: String
    public var css: String
    public var thresholdPace: String

    public init(_ profile: Profile) {
        displayName = profile.displayName ?? ""
        timezone = profile.timezone
        weekStart = profile.weekStart
        weightUnit = profile.weightUnit
        distanceUnit = profile.distanceUnit
        paceUnit = profile.paceUnit
        maxHr = profile.maxHrBpm.map(String.init) ?? ""
        ftp = profile.ftpW.map(String.init) ?? ""
        css = profile.cssSPer100m.map { DurationText.format(seconds: JSNumber.round($0)) } ?? ""
        thresholdPace =
            profile.runThresholdPaceSPerKm.map { UnitFormat.paceToInput($0, profile.paceUnit) } ?? ""
    }
}

/// The messages under the fields.
public struct SettingsProblems: Sendable, Equatable {
    public private(set) var fields: [SettingsField: String]

    public init(_ fields: [SettingsField: String] = [:]) {
        self.fields = fields
    }

    public var isEmpty: Bool { fields.isEmpty }

    public subscript(_ field: SettingsField) -> String? { fields[field] }

    mutating func set(_ field: SettingsField, _ message: String) {
        fields[field] = message
    }

    /// Drops the messages of what was edited since.
    public mutating func clear(from old: SettingsFields, to new: SettingsFields) {
        if old.displayName != new.displayName { fields[.displayName] = nil }
        if old.timezone != new.timezone { fields[.timezone] = nil }
        if old.weekStart != new.weekStart { fields[.weekStart] = nil }
        if old.weightUnit != new.weightUnit { fields[.weightUnit] = nil }
        if old.distanceUnit != new.distanceUnit { fields[.distanceUnit] = nil }
        if old.paceUnit != new.paceUnit { fields[.paceUnit] = nil }
        if old.maxHr != new.maxHr { fields[.maxHr] = nil }
        if old.ftp != new.ftp { fields[.ftp] = nil }
        if old.css != new.css { fields[.css] = nil }
        if old.thresholdPace != new.thresholdPace { fields[.thresholdPace] = nil }
    }
}

/// The settings form over the profile it was made from: the web app's `settings-form.tsx` and
/// `domain/profile/schema.ts`. A field that was not changed is sent back as stored, never through its
/// rounded text.
public struct SettingsDraft: Sendable, Equatable {
    /// The profile the fields were made from. Its `updatedAt` is what a save expects.
    public private(set) var base: Profile
    public var fields: SettingsFields

    public static let nameLimit = 100
    private static let maxHrRange = 100...230
    private static let ftpRange = 50...600
    private static let cssRange = 40.0...300.0
    private static let thresholdRange = 120.0...900.0

    public init(_ profile: Profile) {
        base = profile
        fields = SettingsFields(profile)
    }

    /// The unit the threshold pace is shown and read in: the saved one, whatever the picker says.
    public var thresholdUnit: PaceUnit { base.paceUnit }

    /// Whether there is something to lose by leaving.
    public var isDirty: Bool { fields != SettingsFields(base) }

    /// Takes a profile read again. It never replaces typed text, and a change of the form's own values
    /// elsewhere keeps the old stamp, so that saving ends in a conflict.
    public mutating func receive(_ profile: Profile) {
        // An older copy, such as a saved one, is left alone.
        if let new = Instant(profile.updatedAt), let old = Instant(base.updatedAt), new < old { return }
        if base.hasSameSettings(as: profile) {
            base = profile
        } else if !isDirty {
            self = SettingsDraft(profile)
        }
    }

    /// The form after the server accepted `body`.
    public mutating func saved(_ body: SettingsBody, updatedAt: String) {
        self = SettingsDraft(base.applying(body, updatedAt: updatedAt))
    }

    /// Why the form cannot be sent, by field; empty when it can.
    public func problems() -> SettingsProblems {
        check().problems
    }

    /// Nil when there are problems.
    public func body() -> SettingsBody? {
        let result = check()
        return result.problems.isEmpty ? result.body : nil
    }

    private func check() -> (problems: SettingsProblems, body: SettingsBody) {
        var problems = SettingsProblems()
        let initial = SettingsFields(base)

        var displayName = base.displayName
        if fields.displayName != initial.displayName {
            let name = jsTrim(fields.displayName)
            if name.utf16.count > Self.nameLimit {
                problems.set(.displayName, "Display name can be at most \(Self.nameLimit) characters.")
            }
            displayName = name.isEmpty ? nil : name
        }

        var maxHr = base.maxHrBpm
        if jsTrim(fields.maxHr) != initial.maxHr {
            maxHr = Self.whole(
                fields.maxHr, in: Self.maxHrRange, label: "Max heart rate", field: .maxHr, &problems)
        }
        var ftp = base.ftpW
        if jsTrim(fields.ftp) != initial.ftp {
            ftp = Self.whole(fields.ftp, in: Self.ftpRange, label: "FTP", field: .ftp, &problems)
        }

        var css = base.cssSPer100m
        if jsTrim(fields.css) != initial.css {
            css = Self.time(
                DurationText.parse(fields.css), in: Self.cssRange, field: .css,
                notATime: "Enter CSS as m:ss, for example 1:45.",
                outOfRange: "CSS must be between 0:40 and 5:00 per 100 m.", &problems)
        }

        var pace = base.runThresholdPaceSPerKm
        if jsTrim(fields.thresholdPace) != initial.thresholdPace {
            let unit = thresholdUnit
            let example = unit == .mi ? "7:30" : "4:40"
            let low = UnitFormat.paceToInput(Self.thresholdRange.lowerBound, unit)
            let high = UnitFormat.paceToInput(Self.thresholdRange.upperBound, unit)
            pace = Self.time(
                UnitFormat.parsePace(fields.thresholdPace, unit), in: Self.thresholdRange,
                field: .thresholdPace,
                notATime: "Enter the threshold pace as m:ss, for example \(example).",
                outOfRange: "Threshold pace must be between \(low) and \(high) per \(unit.rawValue).", &problems)
        }

        let body = SettingsBody(
            displayName: displayName, timezone: fields.timezone, weightUnit: fields.weightUnit,
            distanceUnit: fields.distanceUnit, paceUnit: fields.paceUnit, weekStart: fields.weekStart,
            maxHrBpm: maxHr, ftpW: ftp, cssSPer100m: css, runThresholdPaceSPerKm: pace,
            expectedUpdatedAt: base.updatedAt)
        return (problems, body)
    }

    /// Blank is nil; a decimal comma is a point.
    private static func whole(
        _ text: String, in range: ClosedRange<Int>, label: String, field: SettingsField,
        _ problems: inout SettingsProblems
    ) -> Int? {
        let trimmed = jsTrim(text)
        if trimmed.isEmpty { return nil }
        guard let number = Double(trimmed.replacingOccurrences(of: ",", with: ".")), number.isFinite,
            number == number.rounded()
        else {
            problems.set(field, "\(label) must be a whole number")
            return nil
        }
        guard number >= Double(range.lowerBound), number <= Double(range.upperBound) else {
            problems.set(field, "\(label) must be \(range.lowerBound)-\(range.upperBound)")
            return nil
        }
        return Int(number)
    }

    private static func time(
        _ parsed: ParsedDuration, in range: ClosedRange<Double>, field: SettingsField, notATime: String,
        outOfRange: String, _ problems: inout SettingsProblems
    ) -> Double? {
        switch parsed {
        case .empty:
            return nil
        case .raw:
            problems.set(field, notATime)
        case .seconds(let seconds):
            if range.contains(seconds) { return seconds }
            problems.set(field, outOfRange)
        }
        return nil
    }
}

extension Profile {
    /// Whether the values the settings form edits are the same. The coach switches and the stamp are not.
    func hasSameSettings(as other: Profile) -> Bool {
        displayName == other.displayName && timezone == other.timezone && weightUnit == other.weightUnit
            && distanceUnit == other.distanceUnit && paceUnit == other.paceUnit && weekStart == other.weekStart
            && maxHrBpm == other.maxHrBpm && ftpW == other.ftpW && cssSPer100m == other.cssSPer100m
            && runThresholdPaceSPerKm == other.runThresholdPaceSPerKm
    }

    /// Whether the profile holds what `body` sent: how a save with a lost answer is recognised.
    public func shows(_ body: SettingsBody) -> Bool {
        // The database may round the decimals.
        func near(_ a: Double?, _ b: Double?) -> Bool {
            switch (a, b) {
            case (nil, nil): true
            case (let a?, let b?): abs(a - b) < 0.05
            default: false
            }
        }
        return displayName == body.displayName && timezone == body.timezone && weightUnit == body.weightUnit
            && distanceUnit == body.distanceUnit && paceUnit == body.paceUnit && weekStart == body.weekStart
            && maxHrBpm == body.maxHrBpm && ftpW == body.ftpW && near(cssSPer100m, body.cssSPer100m)
            && near(runThresholdPaceSPerKm, body.runThresholdPaceSPerKm)
    }

    func applying(_ body: SettingsBody, updatedAt: String) -> Profile {
        Profile(
            displayName: body.displayName, timezone: body.timezone, weightUnit: body.weightUnit,
            distanceUnit: body.distanceUnit, paceUnit: body.paceUnit, weekStart: body.weekStart,
            maxHrBpm: body.maxHrBpm, ftpW: body.ftpW, cssSPer100m: body.cssSPer100m,
            runThresholdPaceSPerKm: body.runThresholdPaceSPerKm, coachAutoApplyEnabled: coachAutoApplyEnabled,
            coachNutritionEnabled: coachNutritionEnabled, coachWeeklyReviewEnabled: coachWeeklyReviewEnabled,
            updatedAt: updatedAt)
    }
}
