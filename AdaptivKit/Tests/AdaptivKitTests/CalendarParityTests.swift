import Foundation
import Testing

@testable import AdaptivKit

/// Compares the Calendar's markers with what the web app's own code gives for the same answers
/// (`calendar-expected.json`, see Fixtures/README.md).
@Suite struct CalendarParityTests {
    private struct Expected: Decodable {
        struct Day: Decodable {
            let date: CalendarDate
            let fill: String
            let level: Int?
            let planned: Bool
            let missed: Bool
            let isToday: Bool
            let dots: [String]
            let hasGoal: Bool
            let title: String
            let summary: String
            let rows: [Row]
        }

        struct Row: Decodable {
            let id: UUID
            let done: Bool
            let missed: Bool
            let ahead: Bool
            let doneMeta: String?
        }

        struct Week: Decodable {
            let range: String
            let totals: String
        }

        let headers: [String: [String]]
        let grid: [[CalendarDate]]
        let days: [Day]
        let weeks: [Week]
        let week: Week
    }

    private let expected: Expected
    private let month: CalendarViewData

    init() throws {
        expected = try decodeFixture(Expected.self, "calendar-expected")
        month = try decodeFixture(CalendarViewData.self, "calendar-month")
    }

    @Test func gridAndHeaders() throws {
        #expect(try CalendarMath.monthGrid(month.date, weekStart: month.weekStart) == expected.grid)
        #expect(CalendarMath.weekdayHeaders(weekStart: .sunday, style: .narrow) == expected.headers["0"])
        #expect(CalendarMath.weekdayHeaders(weekStart: .monday, style: .narrow) == expected.headers["1"])
    }

    @Test func markersOfEveryDay() throws {
        #expect(expected.days.count >= 28)
        let byDate = CalendarDays.entriesByDate(month.entries)
        let effort = try #require(month.insights?.effort.days)
        for day in expected.days {
            let entries = byDate[day.date] ?? []
            let cell = CalendarDays.monthCell(
                date: day.date, today: month.today, entries: entries,
                effort: effort.first { $0.date == day.date }, done: month.done)
            let fill =
                switch cell.fill {
                case .level: "level"
                case .done: "done"
                case .empty: "none"
                }
            #expect(fill == day.fill, "\(day.date)")
            #expect(cell.level?.rawValue == day.level, "\(day.date)")
            #expect(cell.planned == day.planned, "\(day.date)")
            #expect(cell.missed == day.missed, "\(day.date)")
            #expect(cell.isToday == day.isToday, "\(day.date)")
            #expect(cell.dots == day.dots, "\(day.date)")
            #expect(cell.hasGoal == day.hasGoal, "\(day.date)")
            #expect(CalendarText.dayTitle(day.date) == day.title)
            let summary = CalendarDays.summarizeDay(
                date: day.date, today: month.today, entries: entries, done: month.done)
            #expect(summary.line == day.summary, "\(day.date)")
            checkRows(entries.compactMap(\.workout), day)
        }
    }

    private func checkRows(_ workouts: [CalendarWorkout], _ day: Expected.Day) {
        #expect(workouts.map(\.id) == day.rows.map(\.id), "\(day.date)")
        for (workout, row) in zip(workouts, day.rows) {
            let isDone = CalendarDays.isDone(workout, month.done)
            #expect(isDone == row.done, "\(row.id)")
            #expect(
                CalendarDays.isMissed(workout, date: day.date, today: month.today, month.done) == row.missed, "\(row.id)")
            #expect(
                CalendarDays.isAhead(workout, date: day.date, today: month.today, month.done) == row.ahead, "\(row.id)")
            guard isDone, case .planned = workout else { continue }
            let meta = CalendarDays.rowMeta(
                workout, info: CalendarDays.doneInfo(workout, month.done), isDone: true, unit: month.distanceUnit)
            #expect(meta == row.doneMeta, "\(row.id)")
        }
    }

    @Test func weekRangesAndTotals() throws {
        let byDate = CalendarDays.entriesByDate(month.entries)
        #expect(expected.weeks.count == expected.grid.count)
        for (days, week) in zip(expected.grid, expected.weeks) {
            let entries = days.flatMap { byDate[$0] ?? [] }
            #expect(CalendarText.weekRange(try #require(days.first), try #require(days.last)) == week.range)
            #expect(
                CalendarText.weekTotals(CalendarDays.weekTotals(entries, done: month.done)) == week.totals,
                "\(week.range)")
        }
        let view = try decodeFixture(CalendarViewData.self, "calendar-week")
        #expect(CalendarText.weekRange(view.from, view.to) == expected.week.range)
        #expect(
            CalendarText.weekTotals(CalendarDays.weekTotals(view.entries, done: view.done)) == expected.week.totals)
    }
}
