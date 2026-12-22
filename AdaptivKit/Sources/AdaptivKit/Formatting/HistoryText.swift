import Foundation

/// The text of a history row: ports from `history-client.tsx`, `linked-activity-card.tsx`,
/// `workout-ui.tsx` and `formatClock` of `domain/sessions/duration.ts`.
public enum HistoryText {
    public static func plural(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }

    public static func title(_ row: HistoryViewData.Row) -> String {
        row.planTitle ?? "Unplanned \(row.kind.rawValue) session"
    }

    /// Entered cardio results, or the count of sets and exercises.
    public static func summaryLine(_ row: HistoryViewData.Row, _ unit: DistanceUnit) -> String {
        let garmin = row.source == .known(.garmin)
        if row.kind == .known(.cardio) {
            let parts = [
                row.distanceM.map { UnitFormat.formatSportDistance($0, sport: row.sport?.rawValue, unit) },
                row.durationS.map { DurationText.format(seconds: Double($0)) },
            ].compactMap { $0 }
            if !parts.isEmpty { return parts.joined(separator: " · ") }
            return garmin ? "Recorded on Garmin" : "No results entered"
        }
        if garmin && row.setCount == 0 { return "Recorded on Garmin" }
        return row.setCount == 0
            ? "No sets logged"
            : "\(plural(row.setCount, "set")) · \(plural(row.exerciseCount, "exercise"))"
    }

    /// Distance and heart rate of the linked activity. Garmin's distance of 0 (strength, HIIT) is not a
    /// distance; missing values are left out.
    public static func garminSummary(_ activity: ActivitySummary, _ unit: DistanceUnit = .km) -> [String] {
        var parts: [String] = []
        if let distance = activity.distanceM, distance > 0 {
            parts.append(
                ActivityFormat.formatActivityDistance(JSNumber.round(distance), typeKey: activity.sport, unit))
        }
        if let heartRate = activity.avgHrBpm {
            parts.append("\(JSNumber.string(JSNumber.round(heartRate))) bpm")
        }
        return parts
    }

    /// A skipped workout that an ad-hoc one replaced reads "Replaced". An unknown status is shown as is.
    public static func statusLabel(_ status: String, replaced: Bool = false) -> String {
        if status == "skipped" && replaced { return "Replaced" }
        let labels = [
            "planned": "Planned", "in_progress": "In progress", "completed": "Completed",
            "incomplete": "Incomplete", "skipped": "Skipped", "paused": "Paused", "abandoned": "Abandoned",
        ]
        return labels[status] ?? status
    }

    /// "strength", or the cardio sport; picks the image and colour.
    public static func workoutType(kind: ServerValue<WorkoutKind>, sport: ServerValue<Sport>?) -> String {
        kind == .known(.strength) ? "strength" : sport?.rawValue ?? "other"
    }

    /// "m:ss", or "h:mm:ss" from one hour up.
    public static func formatClock(_ totalSeconds: Int) -> String {
        DurationText.format(seconds: Double(max(0, totalSeconds)))
    }
}
