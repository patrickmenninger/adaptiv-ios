import Foundation

/// How a Garmin activity waiting for review reads.
public struct ReviewSummary: Sendable, Equatable {
    /// "Cycling".
    public let sport: String
    /// Every value Garmin reported: "24.11 mi · 1:02:10 · avg 141 bpm". Empty with none.
    public let line: String
    /// "Cycling 24.11 mi · 1:02:10".
    public let short: String
}

/// Ports of the parts of `domain/activities/{review,format,match}.ts` and `sessions/garmin-stats.ts`
/// that the review sheet uses.
public enum ActivityText {
    /// Garmin's type key as words: "strength_training" is "Strength training".
    public static func sportLabel(_ typeKey: String?) -> String {
        guard let typeKey, !typeKey.isEmpty else { return "Activity" }
        let known = ["running": "Running", "cycling": "Cycling", "strength_training": "Strength training", "hiit": "HIIT"]
        if let label = known[typeKey] { return label }
        return typeKey.split(separator: "_")
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    /// Garmin's type key to the app's workout type: "run", "bike", "swim", "strength", "hiit" or "other".
    public static func workoutType(_ typeKey: String?) -> String {
        let key = typeKey ?? ""
        if key == "strength_training" { return "strength" }
        if key == "hiit" { return "hiit" }
        if key.contains("running") { return "run" }
        if key.contains("cycling") || key.contains("biking") { return "bike" }
        if key.contains("swimming") { return "swim" }
        return "other"
    }

    private static let cardioBySport = [
        "running": "run", "trail_running": "run", "treadmill_running": "run",
        "cycling": "bike", "indoor_cycling": "bike", "virtual_ride": "bike", "road_biking": "bike",
        "mountain_biking": "bike", "lap_swimming": "swim", "open_water_swimming": "swim",
    ]

    /// The cardio sport ("run", "bike" or "swim") of Garmin's type key; nil without one.
    public static func cardioSport(_ typeKey: String?) -> String? {
        typeKey.flatMap { cardioBySport[$0] }
    }

    /// The title "Add as a workout" gives the new workout.
    public static func addedWorkoutTitle(_ typeKey: String?) -> String {
        if typeKey == "strength_training" { return "Strength" }
        if let typeKey, let cardio = cardioBySport[typeKey] { return HomeText.sportLabel(cardio) }
        return sportLabel(typeKey)
    }

    /// A value Garmin did not report is left out, never 0. A distance of 0 is none.
    public static func reviewSummary(
        sport: String?, distanceM: Double?, durationS: Double?, avgHrBpm: Double?, unit: DistanceUnit
    ) -> ReviewSummary {
        var parts: [String] = []
        if let distanceM, distanceM > 0 {
            parts.append(
                UnitFormat.formatSportDistance(JSNumber.round(distanceM), sport: workoutType(sport), unit))
        }
        if let durationS { parts.append(DurationText.format(seconds: JSNumber.round(durationS))) }
        let brief = parts.joined(separator: " · ")
        if let avgHrBpm { parts.append("avg \(JSNumber.string(JSNumber.round(avgHrBpm))) bpm") }
        let label = sportLabel(sport)
        return ReviewSummary(
            sport: label, line: parts.joined(separator: " · "), short: brief.isEmpty ? label : "\(label) \(brief)")
    }

    public static func reviewSummary(_ item: GarminReviewViewData.Item, unit: DistanceUnit) -> ReviewSummary {
        reviewSummary(
            sport: item.sport, distanceM: item.distanceM, durationS: item.durationS, avgHrBpm: item.avgHrBpm,
            unit: unit)
    }
}
