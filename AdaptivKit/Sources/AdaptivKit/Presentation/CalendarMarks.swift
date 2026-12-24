import Foundation

/// How a workout stands, as the month's rings and the week's rows show it.
public enum CalendarMarkState: Sendable, Equatable {
    /// Filled.
    case done
    /// Pale, with an outline: planned or running.
    case ahead
    /// A dashed outline: skipped, or a planned day that went by.
    case skipped
}

public struct CalendarMark: Sendable, Equatable {
    /// "strength", the cardio sport, or "other".
    public let type: String
    public let state: CalendarMarkState
}

extension CalendarDays {
    /// The marks of a day's ring, in the day's order; workouts another one replaced are left out.
    public static func marks(
        _ entries: [CalendarEntry], date: CalendarDate, today: CalendarDate, done: [UUID: CalendarDone]
    ) -> [CalendarMark] {
        entries.compactMap(\.workout).filter { !$0.isReplaced }.prefix(4).map { workout in
            CalendarMark(
                type: workout.type,
                state: isDone(workout, done)
                    ? .done : workout.status == "skipped" || isMissed(workout, date: date, today: today, done)
                        ? .skipped : .ahead)
        }
    }

    static func spoken(_ marks: [CalendarMark]) -> String {
        marks.map { mark in
            let name = mark.type == "strength" ? "Lifting" : HomeText.sportLabel(mark.type)
            switch mark.state {
            case .done: return "\(name) done"
            case .ahead: return "\(name) planned"
            case .skipped: return "\(name) skipped"
            }
        }.joined(separator: ", ")
    }
}

/// `training` of the month view: real training time per day, calculated by the server.
public struct CalendarTraining: Sendable, Equatable, Decodable {
    public struct Day: Sendable, Equatable, Decodable {
        public let date: CalendarDate
        public let doneS: Double
    }

    public let from: CalendarDate
    public let to: CalendarDate
    /// Only days with training.
    public let days: [Day]
    public let daysPerWeek: Double?
    public let weeksInARow: Int
    /// How many days a week has to have to count in the row.
    public let goalDays: Int
}

/// The heat map: a column for every week of the last half year.
public struct CalendarHeatMap: Sendable, Equatable {
    public struct Column: Sendable, Equatable, Identifiable {
        public let id: CalendarDate
        /// Over the first week of a month.
        public let month: String?
        /// 0 (rest) to 4 (two hours or more); nil for a day still to come.
        public let levels: [Int?]
        /// "Mon 21 Dec · 1h 05m" per day; nil for a day still to come.
        public let readings: [String?]
    }

    public let columns: [Column]
    public let daysPerWeek: String
    public let weeksInARow: String
    /// "weeks in a row, 4+ days".
    public let rowLabel: String
    public let accessibilityLabel: String

    public init?(_ training: CalendarTraining, today: CalendarDate) {
        let seconds = Dictionary(training.days.map { ($0.date, $0.doneS) }, uniquingKeysWith: +)
        var columns: [Column] = []
        var start = training.from
        var lastMonth: Int?
        while start <= training.to, columns.count < 60 {
            let dates = (0..<7).compactMap { try? CalendarMath.addDays(start, $0) }
            guard dates.count == 7 else { return nil }
            // A month is named over the first week that begins in it.
            let isNew = start.month != lastMonth
            // The first month's last days have no room for a name before the next one's.
            if isNew, columns.count < 3, columns.first?.month != nil {
                columns[0] = Column(id: columns[0].id, month: nil, levels: columns[0].levels, readings: columns[0].readings)
            }
            lastMonth = start.month
            columns.append(
                Column(
                    id: start, month: isNew ? DateText.britishMonths[start.month - 1] : nil,
                    levels: dates.map { $0 > today ? nil : Self.level(seconds[$0] ?? 0) },
                    readings: dates.map { $0 > today ? nil : Self.reading($0, seconds[$0] ?? 0) }))
            guard let next = try? CalendarMath.addDays(start, 7) else { break }
            start = next
        }
        guard !columns.isEmpty else { return nil }
        self.columns = columns
        daysPerWeek = training.daysPerWeek.map { String(format: "%.1f", $0) } ?? "—"
        weeksInARow = "\(training.weeksInARow)"
        rowLabel = "\(training.weeksInARow == 1 ? "week" : "weeks") in a row, \(training.goalDays)+ days"
        accessibilityLabel =
            "Training on \(training.days.count) days since \(HomeText.dayMonth(training.from)), "
            + "\(daysPerWeek) days a week, \(weeksInARow) \(rowLabel)"
    }

    private static func reading(_ date: CalendarDate, _ seconds: Double) -> String {
        "\(HomeText.dayMonth(date, withWeekday: true)) · \(level(seconds) == 0 ? "Rest" : HomeText.hoursMinutes(seconds))"
    }

    static func level(_ seconds: Double) -> Int {
        switch seconds {
        case ..<1: 0
        case ..<(45 * 60): 1
        case ..<(75 * 60): 2
        case ..<(120 * 60): 3
        default: 4
        }
    }
}

extension CalendarText {
    /// "21 to 27 December", "28 December to 3 January".
    public static func longWeekRange(_ from: CalendarDate, _ to: CalendarDate) -> String {
        let first = from.month == to.month ? "\(from.day)" : "\(from.day) \(longMonths[from.month - 1])"
        return "\(first) to \(to.day) \(longMonths[to.month - 1])"
    }
}

/// "2h 10m of 7h 35m": done and planned time of the shown range.
public enum CalendarTotals {
    public static func text(_ view: CalendarViewData, days: [CalendarDate]) -> String? {
        guard !days.isEmpty, days.allSatisfy({ CalendarDays.isDayLoaded(view, $0) }) else { return nil }
        let byDate = CalendarDays.entriesByDate(view.entries)
        let totals = CalendarDays.weekTotals(days.flatMap { byDate[$0] ?? [] }, done: view.done)
        switch (totals.doneS, totals.plannedS) {
        case (let done?, let planned?): return "\(HomeText.hoursMinutes(done)) of \(HomeText.hoursMinutes(planned))"
        case (nil, let planned?): return "\(HomeText.hoursMinutes(planned)) planned"
        case (let done?, nil): return HomeText.hoursMinutes(done)
        case (nil, nil): return nil
        }
    }
}
