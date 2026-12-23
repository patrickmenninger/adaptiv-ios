import Foundation

/// What the weekly widget draws, made from a week summary. A port of the web app's `render.tsx` and
/// `rings.ts`; the texts are its texts.
public struct WeekWidgetContent: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        /// The server's sport, also for one this build does not know.
        public let id: String
        /// An unknown sport is `other`, for its colour and symbol.
        public let sport: WeekSummaryViewData.SportKey
        public let label: String
        public let color: ThemeValue
        public let completed: String
        /// "/ 3.3h".
        public let planned: String
    }

    /// A ring segment, as fractions of a full circle from 12 o'clock.
    public struct Arc: Sendable, Equatable, Identifiable {
        public let id: String
        public let color: ThemeValue
        public let start: Double
        public let length: Double
    }

    public let title: String
    /// "Mon – Sun".
    public let days: String
    /// "27%", or "—" with nothing planned.
    public let percent: String
    /// Three digits, which are drawn smaller to stay inside the rings.
    public let isFullPercent: Bool
    public let rows: [Row]
    /// "3.5h".
    public let completed: String
    public let isNothingPlanned: Bool
    /// "9.1h left" or "Nothing planned".
    public let badge: String
    /// "+2 untimed", or nil.
    public let untimed: String?
    /// Each sport's share of the planned time.
    public let inner: [Arc]
    /// Each sport's completed time, from where the sport starts on the inner ring.
    public let outer: [Arc]
    /// The whole widget in one sentence.
    public let accessibilityText: String

    public init(_ week: WeekSummaryViewData) {
        title = "This Week"
        days = "\(Self.day(week.weekStart)) \u{2013} \(Self.day(week.weekEnd))"
        percent = week.percent.map { "\(JSNumber.string($0))%" } ?? "\u{2014}"
        isFullPercent = (week.percent ?? 0) >= 100
        rows = week.sports.map { time in
            let sport = time.sport.value ?? .other
            return Row(
                id: time.sport.rawValue, sport: sport, label: Self.label(time.sport),
                color: Self.color(sport), completed: Self.hours(time.completedS),
                planned: "/ \(Self.hours(time.plannedS))h")
        }
        completed = "\(Self.hours(week.completedS))h"
        isNothingPlanned = week.plannedS <= 0
        badge = week.plannedS <= 0 ? "Nothing planned" : "\(Self.hours(week.leftS))h left"
        untimed = week.untimedPlans > 0 ? "+\(week.untimedPlans) untimed" : nil
        (inner, outer) = Self.arcs(week.sports)

        var parts = [
            week.plannedS <= 0
                ? "This week, \(days): nothing planned, \(Self.hours(week.completedS)) hours completed"
                : "This week, \(days): \(week.percent.map { "\(JSNumber.string($0))% done, " } ?? "")"
                    + "\(Self.hours(week.completedS)) of \(Self.hours(week.plannedS)) hours completed, "
                    + "\(Self.hours(week.leftS)) hours left"
        ]
        parts += week.sports.map {
            "\(Self.label($0.sport)) \(Self.hours($0.completedS)) of \(Self.hours($0.plannedS)) hours"
        }
        if week.untimedPlans > 0 {
            parts.append("\(week.untimedPlans) untimed \(week.untimedPlans == 1 ? "workout" : "workouts")")
        }
        accessibilityText = parts.joined(separator: "; ") + "."
    }

    /// The shape of the widget with no numbers of anyone's, to be shown redacted.
    public static let placeholder = WeekWidgetContent(
        WeekSummaryViewData(
            weekStart: .epoch, weekEnd: .epoch, plannedS: 0, completedS: 0, leftS: 0, percent: nil,
            sports: ["run", "lift", "swim", "bike", "other"].map {
                WeekSummaryViewData.SportTime(sport: ServerValue($0), plannedS: 0, completedS: 0)
            },
            untimedPlans: 0))

    private static func day(_ date: CalendarDate) -> String { DateText.weekdays[date.weekday] }

    private static func hours(_ seconds: Double) -> String { JSNumber.fixed1(seconds / 3600) }

    private static func label(_ sport: ServerValue<WeekSummaryViewData.SportKey>) -> String {
        switch sport {
        case .known(.run): "Run"
        case .known(.lift): "Lift"
        case .known(.swim): "Swim"
        case .known(.bike): "Bike"
        case .known(.other): "Other"
        case .unknown(let text): text.isEmpty ? "Other" : text.prefix(1).uppercased() + text.dropFirst()
        }
    }

    /// The dark palette: the widget is always dark.
    private static func color(_ sport: WeekSummaryViewData.SportKey) -> ThemeValue {
        switch sport {
        case .run: ThemeToken.cRun.dark
        case .lift: ThemeToken.cLift.dark
        case .swim: ThemeToken.cSwim.dark
        case .bike: ThemeToken.cBike.dark
        case .other: ThemeToken.cOther.dark
        }
    }

    private static func arcs(_ sports: [WeekSummaryViewData.SportTime]) -> (inner: [Arc], outer: [Arc]) {
        let total = sports.reduce(0) { $0 + $1.plannedS }
        var inner: [Arc] = []
        var outer: [Arc] = []
        guard total > 0 else { return (inner, outer) }
        var start = 0.0
        for time in sports where time.plannedS > 0 {
            let id = time.sport.rawValue
            let color = color(time.sport.value ?? .other)
            inner.append(Arc(id: id, color: color, start: start, length: time.plannedS / total))
            let done = min(time.completedS, time.plannedS) / total
            if done > 0 { outer.append(Arc(id: id, color: color, start: start, length: done)) }
            start += time.plannedS / total
        }
        return (inner, outer)
    }
}
