import Foundation

/// Port of `domain/activities/format.ts` and of `unlinkExplanation` from `link-routes.ts`.
public enum ActivityFormat {
    /// The pace chart leaves a gap below this speed: walk recoveries would flatten the running sections.
    public static let paceChartMinSpeedMps = 1.5

    public static let runningCadenceField = "averageRunningCadenceInStepsPerMinute"

    /// Seconds per km from m/s; nil when the speed is missing or below `minSpeedMps` (standing still).
    public static func paceSPerKm(_ speedMps: Double?, minSpeedMps: Double = 0.5) -> Double? {
        guard let speedMps, speedMps >= minSpeedMps else { return nil }
        return 1000 / speedMps
    }

    /// "5:32 /km" or "8:55 /mi"; `secondsPerKm` is the stored metric pace.
    public static func formatPace(_ secondsPerKm: Double?, _ unit: PaceUnit = .km) -> String? {
        secondsPerKm.map { UnitFormat.formatPace($0, unit) }
    }

    /// Seconds per km as seconds per `unit`, unrounded (chart values).
    public static func paceInUnit(_ secondsPerKm: Double, _ unit: PaceUnit) -> Double {
        unit == .mi ? (secondsPerKm * UnitFormat.metresPerMile) / 1000 : secondsPerKm
    }

    /// "36.0 km/h" or "22.4 mi/h" (follows the distance unit).
    public static func formatSpeed(_ mps: Double?, _ unit: DistanceUnit = .km) -> String? {
        guard let mps else { return nil }
        return unit == .mi
            ? "\(JSNumber.fixed1((mps * 3600) / UnitFormat.metresPerMile)) mi/h"
            : "\(JSNumber.fixed1(mps * 3.6)) km/h"
    }

    /// Garmin type key to the app's workout type: "running" is "run"; "other" when unknown.
    public static func activityWorkoutType(_ typeKey: String?) -> String {
        let key = typeKey ?? ""
        if key == "strength_training" { return "strength" }
        if key == "hiit" { return "hiit" }
        if key.contains("running") { return "run" }
        if key.contains("cycling") || key.contains("biking") { return "bike" }
        if key.contains("swimming") { return "swim" }
        return "other"
    }

    /// The profile's unit, except that Garmin swims stay metric.
    public static func activityDistanceUnit(_ typeKey: String?, _ unit: DistanceUnit) -> DistanceUnit {
        UnitFormat.displayDistanceUnit(sport: activityWorkoutType(typeKey), unit)
    }

    /// A swim in whole metres ("3,150 m"), otherwise in the profile unit.
    public static func formatActivityDistance(_ m: Double, typeKey: String?, _ unit: DistanceUnit) -> String {
        UnitFormat.formatSportDistance(m, sport: activityWorkoutType(typeKey), unit)
    }

    /// Steps/min when the source field is Garmin's running one, otherwise rev/min.
    public static func formatCadence(_ average: Double?, field: String?) -> String? {
        guard let average else { return nil }
        return "\(JSNumber.string(JSNumber.round(average))) \(field == runningCadenceField ? "spm" : "rpm")"
    }

    /// Running cadence is recorded per leg, so steps per minute is calculated as twice that.
    public static func cadenceSeries(_ values: [Double?], running: Bool) -> (values: [Double?], unit: String) {
        running ? (values.map { $0.map { $0 * 2 } }, "spm") : (values, "rpm")
    }

    /// Training effect with one decimal.
    public static func formatTrainingEffect(_ value: Double?) -> String? {
        value.map(JSNumber.fixed1)
    }

    /// "strength_training" is "Strength training"; unknown keys are title-cased.
    public static func sportLabel(_ typeKey: String?) -> String {
        guard let typeKey, !typeKey.isEmpty else { return "Activity" }
        switch typeKey {
        case "running": return "Running"
        case "cycling": return "Cycling"
        case "strength_training": return "Strength training"
        case "hiit": return "HIIT"
        default:
            return typeKey.split(separator: "_")
                .map { $0.prefix(1).uppercased() + $0.dropFirst() }
                .joined(separator: " ")
        }
    }

    public static func isRunning(_ sport: String?) -> Bool {
        sport == "running" || sport == "trail_running" || sport == "treadmill_running"
    }

    /// What the Unlink confirmation says.
    /// - Parameters:
    ///   - auto: The sync linked it itself.
    ///   - garminSession: The link's session was made from this activity.
    public static func unlinkExplanation(
        auto: Bool, garminSession: Bool, planOrigin: String?, planTitle: String?
    ) -> String {
        let plan = planTitle ?? "the workout"
        if planOrigin == Origin.garmin.rawValue {
            return "Unlink removes the workout added from this activity (\(plan)). "
                + "If it replaced a planned workout, that one comes back to planned."
        }
        if garminSession && auto {
            return "Unlink returns \(plan) to planned. Garmin won't complete it again on its own."
        }
        if garminSession { return "Unlink returns \(plan) to planned." }
        return "Remove the link between this activity and the workout? Both stay; only the link is deleted."
    }

    public static func unlinkExplanation(_ link: ActivityLink) -> String {
        unlinkExplanation(
            auto: link.linkedBySync, garminSession: link.session?.source == .known(.garmin),
            planOrigin: link.plan?.origin.rawValue, planTitle: link.plan?.title)
    }
}
