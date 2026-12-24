import Foundation

/// One set of a completed exercise, as its summary line needs it.
public struct DoneSet: Sendable, Equatable {
    public struct Logged: Sendable, Equatable {
        public let reps: Int
        public let weightKg: Double?

        public init(reps: Int, weightKg: Double?) {
            self.reps = reps
            self.weightKg = weightKg
        }
    }

    public let logged: Logged?
    public let isPlanned: Bool
    public let isRemoved: Bool

    public init(logged: Logged?, isPlanned: Bool, isRemoved: Bool) {
        self.logged = logged
        self.isPlanned = isPlanned
        self.isRemoved = isRemoved
    }
}

/// One stat of the summary at the top of a finished workout.
public struct DoneStat: Sendable, Equatable, Identifiable {
    public let label: String
    public let value: String
    public let unit: String
    public let sub: String

    public var id: String { label }

    public init(label: String, value: String, unit: String, sub: String) {
        self.label = label
        self.value = value
        self.unit = unit
        self.sub = sub
    }
}

public struct StrengthStats: Sendable, Equatable {
    /// "—" for a Garmin session, which has no sets.
    public let exercisesDone: String
    public let activeTime: String
    public let volume: String
}

/// Sets, reps and volume of one exercise (calculated).
public struct VolumeFigures: Sendable, Equatable {
    public let sets: Int
    public let reps: Int
    public let volume: String
}

/// Ports of the text of the finished workout: `domain/sessions/{done-exercise,removed-status,superset,
/// view-stats,garmin-stats,cardio-results,cardio-completed,deviations,logger-focus,notes}.ts` and
/// `formatSetSummary`. A missing value is "—", never 0; bodyweight has no weight.
public enum SessionText {
    public static let missing = "—"
    public static let bodyweight = "BW"

    private static func plural(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }

    // MARK: - Exercises

    /// "3 of 4 sets · top 77.5 kg × 8 · 1 removed".
    public static func doneExerciseSummary(_ rows: [DoneSet], unit: WeightUnit) -> String {
        let logged = rows.compactMap(\.logged)
        let planned = rows.filter(\.isPlanned).count
        let removed = rows.filter(\.isRemoved).count
        if logged.isEmpty {
            var parts = [planned > 0 ? "\(plural(planned, "set")) planned" : "No sets logged"]
            if removed > 0 { parts.append("\(removed) removed") }
            return parts.joined(separator: " · ")
        }
        var parts = [
            logged.count < planned ? "\(logged.count) of \(plural(planned, "set"))" : plural(logged.count, "set")
        ]
        var top: (weight: Double, reps: Int)?
        for set in logged {
            guard let weight = set.weightKg else { continue }
            if let best = top, !(weight > best.weight || (weight == best.weight && set.reps > best.reps)) { continue }
            top = (weight, set.reps)
        }
        if let top {
            parts.append("top \(UnitFormat.formatWeight(top.weight, unit)) × \(top.reps)")
        } else {
            parts.append("bodyweight")
        }
        if removed > 0 { parts.append("\(removed) removed") }
        return parts.joined(separator: " · ")
    }

    /// "Replaced with X — reason · 2 logged" or "Removed — reason".
    public static func removedStatus(replacedWith: String?, reason: String?, loggedCount: Int) -> String {
        let why = jsTrim(reason ?? "")
        var text = replacedWith.map { "Replaced with \($0)" } ?? "Removed"
        if !why.isEmpty { text += " — \(why)" }
        if loggedCount > 0 { text += " · \(loggedCount) logged" }
        return text
    }

    /// "A1", "A2", "B1"… for every block of a superset, in order of position.
    public static func supersetLabels<Key: Hashable>(
        _ blocks: [(key: Key, position: Int, superset: UUID?)]
    ) -> [Key: String] {
        var letters: [UUID: Int] = [:]
        var counts: [UUID: Int] = [:]
        var labels: [Key: String] = [:]
        let ordered = blocks.enumerated().sorted {
            ($0.element.position, $0.offset) < ($1.element.position, $1.offset)
        }
        for (_, block) in ordered {
            guard let superset = block.superset else { continue }
            let group = letters[superset] ?? letters.count
            letters[superset] = group
            let number = (counts[superset] ?? 0) + 1
            counts[superset] = number
            let letter = group < 26 ? String(UnicodeScalar(UInt8(65 + group))) : "G\(group + 1)"
            labels[block.key] = "\(letter)\(number)"
        }
        return labels
    }

    /// "A" of "A2".
    public static func supersetLetter(_ label: String) -> String {
        var letter = Substring(label)
        while let last = letter.last, last.isASCII, last.isNumber { letter = letter.dropLast() }
        return String(letter)
    }

    /// "BP" for "Bench Press", two letters of a single word.
    public static func exerciseInitials(_ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace).filter { $0.first?.isLetter == true }
        guard let first = words.first else { return "?" }
        let text = words.count > 1 ? "\(first.prefix(1))\(words[1].prefix(1))" : String(first.prefix(2))
        return text.uppercased()
    }

    /// The first letter of each word in capitals, as the web app's tags are shown.
    public static func capitalizedWords(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false)
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    /// A planned set: "5–6 reps @ 100 kg · RPE 8", or "No targets".
    public static func setSummary(
        reps: Int?, repsMax: Int?, weightKg: Double?, rpe: Double?, unit: WeightUnit
    ) -> String {
        let count = reps.map { low in
            if let repsMax, repsMax != low { return "\(low)–\(repsMax) reps" }
            return "\(low) reps"
        }
        let load = weightKg.map { UnitFormat.formatWeight($0, unit) }
        let main: String? =
            if let count, let load { "\(count) @ \(load)" } else { count ?? load.map { "@ \($0)" } }
        let parts = [main, rpe.map { "RPE \(JSNumber.string($0))" }].compactMap { $0 }
        return parts.isEmpty ? "No targets" : parts.joined(separator: " · ")
    }

    /// A logged set: "6 reps @ 100 kg · RPE 8.5". Without a weight there is none to show.
    public static func loggedSet(reps: Int, weightKg: Double?, rpe: Double?, unit: WeightUnit) -> String {
        var text = "\(reps) reps"
        if let weightKg { text += " @ \(UnitFormat.formatWeight(weightKg, unit))" }
        if let rpe { text += " · RPE \(JSNumber.string(rpe))" }
        return text
    }

    // MARK: - Strength totals

    /// Reps × weight over the sets that have a weight (a logged 0 is a real 0); nil when none has one.
    public static func volumeKg(_ sets: [(reps: Int, weightKg: Double?)]) -> Double? {
        let weighted = sets.compactMap { set in set.weightKg.map { Double(set.reps) * $0 } }
        return weighted.isEmpty ? nil : weighted.reduce(0, +)
    }

    /// Bodyweight-only sets read "BW"; with nothing logged the volume is missing.
    private static func volumeText(_ sets: [LoggedSet], unit: WeightUnit) -> String {
        if let kg = volumeKg(sets.map { ($0.reps, $0.weightKg) }) { return UnitFormat.formatVolume(kg, unit) }
        return sets.isEmpty ? missing : bodyweight
    }

    public static func finishedStrengthStats(
        _ sets: [LoggedSet], activeDurationS: Int?, unit: WeightUnit
    ) -> StrengthStats {
        StrengthStats(
            exercisesDone: String(Set(sets.map(\.sessionExerciseId)).count),
            activeTime: activeDurationS.map(SessionClock.clock) ?? missing,
            volume: volumeText(sets, unit: unit))
    }

    /// Only the duration of a Garmin session is known.
    public static func garminStrengthStats(activeDurationS: Int?) -> StrengthStats {
        StrengthStats(
            exercisesDone: missing, activeTime: activeDurationS.map(SessionClock.clock) ?? missing,
            volume: missing)
    }

    /// "10.2 km" is ("10.2", "km"); a value without a unit stays whole.
    public static func splitUnit(_ text: String) -> (value: String, unit: String) {
        guard let space = text.lastIndex(of: " ") else { return (text, "") }
        return (String(text[..<space]), String(text[text.index(after: space)...]))
    }

    public static func strengthDoneStats(_ stats: StrengthStats, fromGarmin: Bool) -> [DoneStat] {
        let volume = splitUnit(stats.volume)
        return [
            DoneStat(
                label: "Active time", value: stats.activeTime, unit: "",
                sub: fromGarmin && stats.activeTime != missing ? "Garmin" : ""),
            DoneStat(label: "Exercises", value: stats.exercisesDone, unit: "", sub: ""),
            DoneStat(label: "Total volume", value: volume.value, unit: volume.unit, sub: ""),
        ]
    }

    /// Per exercise in first-logged order, and the totals.
    public static func volumeByExercise(
        _ sets: [LoggedSet], unit: WeightUnit
    ) -> (rows: [(exerciseId: UUID, figures: VolumeFigures)], total: VolumeFigures) {
        func figures(_ list: [LoggedSet]) -> VolumeFigures {
            VolumeFigures(
                sets: list.count, reps: list.reduce(0) { $0 + $1.reps }, volume: volumeText(list, unit: unit))
        }
        var seen: Set<UUID> = []
        let order = sets.map(\.exerciseId).filter { seen.insert($0).inserted }
        let rows = order.map { id in (exerciseId: id, figures: figures(sets.filter { $0.exerciseId == id })) }
        return (rows, figures(sets))
    }

    // MARK: - Garmin

    /// "Running" and "5.6 km · 33:00 · avg 148 bpm", of what Garmin reported.
    public static func garminSummary(
        sport: String?, distanceM: Double?, durationS: Double?, avgHrBpm: Double?, unit: DistanceUnit
    ) -> (sport: String, line: String) {
        var parts: [String] = []
        // Garmin reports distance 0 for strength and HIIT: that is no distance.
        if let distanceM, distanceM > 0 {
            parts.append(ActivityFormat.formatActivityDistance(JSNumber.round(distanceM), typeKey: sport, unit))
        }
        if let durationS { parts.append(DurationText.format(seconds: JSNumber.round(durationS))) }
        if let avgHrBpm { parts.append("avg \(JSNumber.string(JSNumber.round(avgHrBpm))) bpm") }
        return (ActivityText.sportLabel(sport), parts.joined(separator: " · "))
    }

    // MARK: - Cardio

    /// Seconds per km or mile (run) or per 100 m (swim), calculated; nil for other sports or without both.
    public static func derivedPace(
        sport: String?, distanceM: Double?, durationS: Double?, paceUnit: PaceUnit
    ) -> (seconds: Double, per: String)? {
        guard sport == "run" || sport == "swim", let distanceM, let durationS, distanceM > 0, durationS > 0
        else { return nil }
        if sport == "swim" { return (JSNumber.round(durationS / distanceM * 100), "100 m") }
        let per = paceUnit == .mi ? UnitFormat.metresPerMile : 1000
        return (JSNumber.round(durationS / distanceM * per), paceUnit.rawValue)
    }

    public static func paceText(_ seconds: Double, per: String) -> String {
        "\(DurationText.format(seconds: seconds)) /\(per)"
    }

    /// Distance, duration and calculated pace of the server's actual values.
    public static func cardioInsightStats(
        sport: String?, actuals: FinishedCardioView.Actuals, distanceUnit: DistanceUnit
    ) -> (distance: String, duration: String, pace: String) {
        (
            actuals.distance.map {
                UnitFormat.formatSportDistance(JSNumber.round($0.value), sport: sport, distanceUnit)
            } ?? missing,
            actuals.time.map { DurationText.format(seconds: JSNumber.round($0.value)) } ?? missing,
            actuals.pace.map { paceText($0.seconds, per: $0.per) } ?? missing
        )
    }

    /// Distance, time and average heart rate of the server's actual values, each over the plan's figure
    /// or where the value came from; and a sentence saying where they all came from.
    public static func completedCardioStats(
        sport: String?, actuals: FinishedCardioView.Actuals, planDistance: String?, planDuration: String?,
        distanceUnit: DistanceUnit
    ) -> (stats: [DoneStat], caption: String?) {
        let distance = actuals.distance.map {
            splitUnit(UnitFormat.formatSportDistance(JSNumber.round($0.value), sport: sport, distanceUnit))
        }
        // The plan's unit is dropped when it is the actual's ("plan 10" under "10.2 km").
        let planned = planDistance.map { plan in
            let parts = splitUnit(plan)
            return parts.unit == distance?.unit ? parts.value : plan
        }
        func sub(_ plan: String?, _ actual: PickedValue?) -> String {
            plan.map { "plan \($0)" } ?? actual?.from.rawValue ?? "not recorded"
        }
        let stats = [
            DoneStat(
                label: "Distance", value: distance?.value ?? missing, unit: distance?.unit ?? "",
                sub: sub(planned, actuals.distance)),
            DoneStat(
                label: "Time",
                value: actuals.time.map { DurationText.format(seconds: JSNumber.round($0.value)) } ?? missing,
                unit: "", sub: sub(planDuration, actuals.time)),
            DoneStat(
                label: "Avg HR", value: actuals.hr.map { JSNumber.string(JSNumber.round($0.value)) } ?? missing,
                unit: "", sub: actuals.hr.map { "bpm · \($0.from.rawValue)" } ?? "not recorded"),
        ]
        let found = [("distance", actuals.distance), ("time", actuals.time), ("avg HR", actuals.hr)]
            .compactMap { name, value in value.map { (name: name, from: $0.from) } }
        let caption: String? =
            if let first = found.first {
                if found.contains(where: { $0.from != first.from }) {
                    "Actual values: \(found.map { "\($0.name) \($0.from.rawValue)" }.joined(separator: ", "))."
                } else if first.from == .known(.garmin) {
                    "Actual values are from the linked Garmin activity."
                } else {
                    "Actual values are as logged by you."
                }
            } else {
                nil
            }
        return (stats, caption)
    }

    /// A rep's bar in percent of the fastest: never below 12, and none without a pace.
    public static func repBarPercent(pace: Double?, fastest: Double?) -> Double {
        guard let pace, let fastest, pace > 0 else { return 0 }
        return max(12, min(100, fastest / pace * 100))
    }

    /// "Thu 3 Dec · 7:05 AM"; nil for a timezone this device does not know.
    public static func cardioDateLabel(_ date: Date, timeZone: String) -> String? {
        guard let day = DateText.today(in: timeZone, now: date),
            let time = TimeFormat.formatInstantTime12(date, timeZone: timeZone)
        else { return nil }
        return "\(HomeText.dayMonth(day, withWeekday: true)) · \(time)"
    }

    // MARK: - Changes and notes

    /// A kind this build does not know keeps its own name.
    public static func deviationLabel(_ kind: ServerValue<DeviationKind>) -> String {
        guard let kind = kind.value else { return kind.rawValue }
        return switch kind {
        case .removedExercise: "Removed exercise"
        case .removedSet: "Removed set"
        case .reducedWeight: "Reduced weight"
        case .fewerReps: "Fewer reps"
        case .shortenedDuration: "Shortened duration"
        case .intensityChange: "Intensity change"
        case .substitutedExercise: "Substituted exercise"
        case .other: "Other change"
        }
    }

    // The words the web app's buttons show; a number outside the scale is shown as it is.
    public static func feeling(_ value: Int) -> String {
        [1: "Awful", 2: "Poor", 3: "Okay", 4: "Good", 5: "Great"][value] ?? String(value)
    }

    public static func fatigue(_ value: Int) -> String {
        let labels = [0: "None", 1: "Very fresh", 2: "Fresh", 3: "Moderate", 4: "Tired", 5: "Exhausted"]
        return labels[value].map { "\(value) · \($0)" } ?? String(value)
    }

    public static func pain(_ value: Int) -> String {
        let labels = [0: "No pain", 1: "Very mild", 2: "Mild", 3: "Moderate", 4: "Strong", 5: "Severe"]
        return labels[value].map { "\(value) · \($0)" } ?? String(value)
    }
}
