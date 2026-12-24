import Foundation

/// A done and a planned distance in one unit, for "18.4 / 32 km".
public struct DistancePair: Sendable, Equatable {
    public let done: String
    public let planned: String
    public let unit: String

    public init(done: String, planned: String, unit: String) {
        self.done = done
        self.planned = planned
        self.unit = unit
    }
}

public struct DistanceValue: Sendable, Equatable {
    public let value: String
    public let unit: String

    public init(value: String, unit: String) {
        self.value = value
        self.unit = unit
    }
}

/// The small formatters of Home. Ports of the parts of `domain/home-tide.ts`, `today.ts`,
/// `plan-phases.ts`, `recovery/series.ts`, `coaching/recommendations.ts` and `workout-ui.tsx` it uses.
public enum HomeText {
    // MARK: - Dates

    /// "TUE 1 DEC".
    public static func headerDate(_ date: CalendarDate) -> String {
        "\(DateText.weekdays[date.weekday]) \(date.day) \(DateText.britishMonths[date.month - 1])".uppercased()
    }

    /// "Wednesday 23 December".
    public static func fullDate(_ date: CalendarDate) -> String {
        "\(CalendarText.longWeekdays[date.weekday]) \(date.day) \(CalendarText.longMonths[date.month - 1])"
    }

    /// "Wednesday 23 Dec".
    public static func longHeaderDate(_ date: CalendarDate) -> String {
        let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        return "\(names[date.weekday]) \(date.day) \(DateText.britishMonths[date.month - 1])"
    }

    /// "1–7 Dec", or "30 Nov – 6 Dec" when the week spans two months.
    public static func weekRange(_ start: CalendarDate, _ end: CalendarDate) -> String {
        let startMonth = DateText.britishMonths[start.month - 1]
        let endMonth = DateText.britishMonths[end.month - 1]
        if start.year == end.year && start.month == end.month {
            return "\(start.day)–\(end.day) \(endMonth)"
        }
        return "\(start.day) \(startMonth) – \(end.day) \(endMonth)"
    }

    /// "Sun 14 Feb" (with the weekday) or "29 Nov". With `currentYear`, another year is added.
    public static func dayMonth(_ date: CalendarDate, withWeekday: Bool = false, currentYear: Int? = nil) -> String {
        var text = "\(date.day) \(DateText.britishMonths[date.month - 1])"
        if let currentYear, date.year != currentYear { text += " \(CivilTime.pad(date.year, 4))" }
        return withWeekday ? "\(DateText.weekdays[date.weekday]) \(text)" : text
    }

    /// "Dec 22", as the recovery screens write a night.
    public static func recoveryDay(_ date: CalendarDate) -> String {
        "\(DateText.usMonths[date.month - 1]) \(date.day)"
    }

    /// Whole days from `today` to `date`; negative when past.
    public static func daysUntil(_ today: CalendarDate, _ date: CalendarDate) -> Int {
        date.epochDays - today.epochDays
    }

    /// "Morning" before noon, "Afternoon" before 6 PM, else "Evening", by the clock of the profile
    /// timezone. Nil for a timezone this device does not know.
    public static func greeting(timeZone: String, now: Date) -> String? {
        guard let zone = TimeZone(identifier: timeZone) else { return nil }
        let hour = DateText.wallClock(now, in: zone).hour
        return hour < 12 ? "Morning" : hour < 18 ? "Afternoon" : "Evening"
    }

    // MARK: - Durations

    /// "+18m", "−1h 05m", "±0m".
    public static func deltaSeconds(_ seconds: Double) -> String {
        let minutes = JSNumber.round(seconds / 60)
        if minutes == 0 { return "±0m" }
        let total = Int(abs(minutes))
        let body = total >= 60 ? "\(total / 60)h \(CivilTime.pad(total % 60, 2))m" : "\(total)m"
        return "\(minutes > 0 ? "+" : "−")\(body)"
    }

    /// "6h 48m" or "38m".
    public static func hoursMinutes(_ seconds: Double) -> String {
        let total = Int(JSNumber.round(seconds / 60))
        return total >= 60 ? "\(total / 60)h \(CivilTime.pad(total % 60, 2))m" : "\(total)m"
    }

    /// "45 min"; nil when unknown or under half a minute.
    public static func plannedMinutes(_ seconds: Int?) -> String? {
        guard let seconds else { return nil }
        let minutes = Int(JSNumber.round(Double(seconds) / 60))
        return minutes > 0 ? "\(minutes) min" : nil
    }

    /// Whole seconds since `start`, never negative.
    public static func elapsedSeconds(since start: Date, now: Date) -> Int {
        max(0, Int(now.timeIntervalSince(start).rounded(.down)))
    }

    /// "32:14", or "1:02:14" from an hour on.
    public static func elapsed(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let tail = "\(CivilTime.pad((s % 3600) / 60, 2)):\(CivilTime.pad(s % 60, 2))"
        return s >= 3600 ? "\(s / 3600):\(tail)" : tail
    }

    // MARK: - Today's workouts

    /// The first four exercise names, then how many more. Nil with no names.
    public static func exerciseNames(_ names: [String]?, max: Int = 4) -> String? {
        let list = (names ?? []).map(jsTrim).filter { !$0.isEmpty }
        if list.isEmpty { return nil }
        var shown = Array(list.prefix(max))
        if list.count > shown.count { shown.append("+\(list.count - shown.count)") }
        return shown.joined(separator: " · ")
    }

    /// "Run", "Bike", "Swim", "Other"; an unknown sport keeps its text.
    public static func sportLabel(_ sport: String) -> String {
        ["run": "Run", "bike": "Bike", "swim": "Swim", "other": "Other"][sport] ?? sport
    }

    /// A skipped workout that another one replaced reads "Replaced".
    public static func statusLabel(_ status: String, replaced: Bool = false) -> String {
        if status == "skipped" && replaced { return "Replaced" }
        let labels = [
            "planned": "Planned", "in_progress": "In progress", "completed": "Completed",
            "incomplete": "Incomplete", "skipped": "Skipped", "paused": "Paused", "abandoned": "Abandoned",
        ]
        return labels[status] ?? status
    }

    /// "Strength · 60 min · 6 exercises", "Run · 40 min · 7 km" as parts. Missing parts are left out.
    public static func workoutMetaParts(
        kind: String, sport: String?, plannedDurationS: Int?, exerciseCount: Int? = nil,
        plannedDistanceM: Double? = nil, unit: DistanceUnit = .km
    ) -> [String] {
        var parts = [kind == "strength" ? "Strength" : sport.map(sportLabel) ?? "Cardio"]
        if let plannedDurationS, plannedDurationS != 0 {
            let minutes = Int(JSNumber.round(Double(plannedDurationS) / 60))
            if minutes != 0 { parts.append("\(minutes) min") }
        }
        if kind == "strength", let exerciseCount, exerciseCount != 0 {
            parts.append("\(exerciseCount) \(exerciseCount == 1 ? "exercise" : "exercises")")
        }
        if kind == "cardio", let plannedDistanceM, plannedDistanceM != 0 {
            parts.append(planDistance(plannedDistanceM, sport: sport, unit))
        }
        return parts
    }

    /// "3 planned · 1 unplanned · 1 underway"; the extra parts only when non-zero.
    public static func todayCount(total: Int, unplanned: Int, underway: Int) -> String {
        var parts = ["\(total - unplanned) planned"]
        if unplanned > 0 { parts.append("\(unplanned) unplanned") }
        if underway > 0 { parts.append("\(underway) underway") }
        return parts.joined(separator: " · ")
    }

    /// "2 coach notes, caution".
    public static func noteMarkLabel(count: Int, top: String) -> String {
        "\(count) coach note\(count == 1 ? "" : "s")\(top == "info" ? "" : ", \(top)")"
    }

    // MARK: - Distances

    private static func metres(per unit: DistanceUnit) -> Double {
        unit == .mi ? UnitFormat.metresPerMile : 1000
    }

    /// `value.toFixed(1)`: the exact binary value, ties away from zero.
    static func fixed1(_ value: Double) -> String {
        // A double lies exactly between two tenths only when it is an odd number of quarters.
        let quarters = abs(value) * 4
        if quarters == quarters.rounded(.down), quarters.truncatingRemainder(dividingBy: 2) == 1 {
            let magnitude = String(format: "%.1f", abs(value).nextUp)
            return value < 0 ? "-" + magnitude : magnitude
        }
        return String(format: "%.1f", value)
    }

    private static func trimmed(_ value: Double) -> String {
        let text = fixed1(value)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }

    /// Swim in whole metres, other sports in km or mi with at most one decimal.
    public static func planDistance(_ m: Double, sport: String?, _ unit: DistanceUnit) -> String {
        if sport == "swim" { return UnitFormat.formatSportDistance(m, sport: sport, unit) }
        return "\(trimmed(m / metres(per: unit))) \(unit.rawValue)"
    }

    public static func distancePair(done: Double, planned: Double, sport: String, _ unit: DistanceUnit) -> DistancePair {
        if sport == "swim" {
            return DistancePair(
                done: JSNumber.grouped(JSNumber.round(done)), planned: JSNumber.grouped(JSNumber.round(planned)),
                unit: "m")
        }
        let per = metres(per: unit)
        return DistancePair(done: trimmed(done / per), planned: trimmed(planned / per), unit: unit.rawValue)
    }

    /// A weekly-volume value; nil (unknown, not zero) has none.
    public static func volumeDistance(_ m: Double?, sport: String, _ unit: DistanceUnit) -> DistanceValue? {
        guard let m else { return nil }
        if sport == "swim" { return DistanceValue(value: JSNumber.grouped(JSNumber.round(m)), unit: "m") }
        return DistanceValue(value: m == 0 ? "0" : fixed1(m / metres(per: unit)), unit: unit.rawValue)
    }

    // MARK: - Gauges and bars

    /// 0...1 of the sleep-score arc; nil with no score.
    public static func gaugeFraction(_ score: Double?) -> Double? {
        guard let score, score.isFinite else { return nil }
        return min(max(score, 0), 100) / 100
    }

    /// Warm-up and cool-down are drawn at 40% of the sport colour.
    public static func stripOpacity(_ kind: String) -> Double {
        kind == "warmup" || kind == "cooldown" ? 0.4 : 1
    }

    /// "5.5", "6", "0.8".
    public static func hours(_ hours: Double) -> String {
        JSNumber.string(JSNumber.round(hours * 10) / 10)
    }

    /// 0...1 of the tallest bar; nil for an empty slot.
    public static func barShare(_ hours: Double?, maxHours: Double) -> Double? {
        guard let hours, maxHours > 0 else { return nil }
        return hours / maxHours
    }

    /// The spoken summary of the plan-phases chart.
    public static func describePhases(_ chart: HomeGoal.Phases) -> String {
        let parts = chart.groups.map { group in
            let count = group.weeks.count
            let weeks = group.weeks
                .map { week in week.hours.map { "\(hours($0)) h" } ?? "none planned" }
                .joined(separator: ", ")
            return "\(group.label), \(count) week\(count == 1 ? "" : "s"): \(weeks)"
        }
        return "Planned hours per week by phase. \(parts.joined(separator: ". "))."
    }

    // MARK: - Goals

    /// "Half Ironman"; an unknown type keeps its text.
    public static func goalTypeLabel(_ type: String) -> String {
        let labels = [
            "ironman": "Ironman", "half_ironman": "Half Ironman", "marathon": "Marathon",
            "half_marathon": "Half marathon", "5k_10k": "5K / 10K", "cycling_event": "Cycling event",
            "strength": "Strength", "general_fitness": "General fitness", "custom": "Custom",
        ]
        return labels[type] ?? type
    }
}
