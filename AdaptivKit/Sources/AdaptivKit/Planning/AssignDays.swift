import Foundation

// Port of the rest of `domain/plan/assign-days.ts` and of the assignment rules in
// `domain/plan/template-form.ts`; the month grid itself is `DaySelection`.

/// The planned workouts ticked "Replace" on each day. A day with none ticked adds the general
/// workout as an extra one.
public struct ReplaceChoices: Sendable, Equatable {
    private var ticked: [CalendarDate: [UUID]]

    public init(_ ticked: [CalendarDate: [UUID]] = [:]) {
        self.ticked = ticked
    }

    public func ticks(on date: CalendarDate) -> [UUID] { ticked[date] ?? [] }

    public func isTicked(_ id: UUID, on date: CalendarDate) -> Bool { ticks(on: date).contains(id) }

    /// "Add as an extra workout" is what nothing ticked means.
    public func isAdding(on date: CalendarDate) -> Bool { ticks(on: date).isEmpty }

    /// Ticks or unticks one workout of `date`; other days are untouched.
    public mutating func toggle(_ id: UUID, on date: CalendarDate) {
        var list = ticks(on: date)
        if list.contains(id) { list.removeAll { $0 == id } } else { list.append(id) }
        ticked[date] = list
    }

    public mutating func addInstead(on date: CalendarDate) {
        ticked[date] = []
    }

    /// Drops ticks for workouts and days that a fresh check no longer lists.
    public mutating func prune(to days: [AssignConflictsViewData.Day]) {
        var kept: [CalendarDate: [UUID]] = [:]
        for day in days {
            let present = Set(day.workouts.map(\.id))
            let list = ticks(on: day.date).filter { present.contains($0) }
            if !list.isEmpty { kept[day.date] = list }
        }
        ticked = kept
    }

    /// What is sent to be replaced: every ticked workout still listed, once, in the days' order.
    public func ids(in days: [AssignConflictsViewData.Day]) -> [UUID] {
        var ids: [UUID] = []
        for day in days {
            let present = Set(day.workouts.map(\.id))
            for id in ticks(on: day.date) where present.contains(id) && !ids.contains(id) {
                ids.append(id)
            }
        }
        return ids
    }

    /// "Replace: Legs 7:30 AM"; the time only when there is one.
    public static func label(title: String, time: TimeOfDay?) -> String {
        "Replace: \(title)" + (TimeFormat.formatTime12(time).map { " \($0)" } ?? "")
    }
}

public enum AssignRules {
    public static let maxReplaceIds = 200

    public struct Problem: Error, Sendable, Equatable {
        public let message: String
    }

    /// The server's answer to replacing a workout that is no longer as it was listed says this.
    public static func needsReview(_ message: String) -> Bool {
        message.contains("Review the days again")
    }

    /// The assignment to send, or why not. Repeated days count once.
    /// - Parameter time: "HH:MM", or "" for none.
    public static func body(
        dates: [CalendarDate], time: String, goalId: UUID?, replaceIds: [UUID]
    ) throws(Problem) -> AssignBody {
        let days = Set(dates).sorted()
        if days.isEmpty { throw Problem(message: "Choose at least one day.") }
        if days.count > DaySelection.limit {
            throw Problem(message: "Choose at most \(DaySelection.limit) days at a time.")
        }
        var clock: InputTime?
        let text = jsTrim(time)
        if !text.isEmpty {
            clock = InputTime(text)
            if clock == nil || text.count != 5 { throw Problem(message: "Enter a valid time (HH:MM).") }
        }
        if replaceIds.count > maxReplaceIds { throw Problem(message: "Too many workouts to replace.") }
        if Set(replaceIds).count != replaceIds.count {
            throw Problem(message: "A workout to replace was chosen twice. Review the days again.")
        }
        return AssignBody(
            dates: days, time: clock, goalId: goalId, replaceIds: replaceIds.isEmpty ? nil : replaceIds)
    }

    /// "Added to 3 days · replaced 1 workout".
    public static func success(days: Int, replaced: Int) -> String {
        var text = "Added to \(days) \(days == 1 ? "day" : "days")"
        if replaced > 0 { text += " · replaced \(replaced) \(replaced == 1 ? "workout" : "workouts")" }
        return text
    }
}
