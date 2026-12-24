import Foundation
import Testing

@testable import AdaptivKit

struct CalendarMarksTests {
    private func d(_ text: String) -> CalendarDate { CalendarDate(text)! }

    private func plan(_ day: String, _ sport: String?, _ status: String, replaced: Bool = false) throws -> CalendarEntry {
        let entry: [String: Any] = [
            "type": "planned", "date": day, "id": UUID().uuidString, "title": "T", "kind": sport == nil ? "strength" : "cardio",
            "sport": sport.map { $0 as Any } ?? NSNull(), "status": status, "rescheduled": false, "time": NSNull(),
            "durationS": 2700, "adhoc": false, "replaced": replaced, "sessionId": NSNull(),
        ]
        return try JSONDecoder().decode(CalendarEntry.self, from: JSONSerialization.data(withJSONObject: entry))
    }

    @Test func eachWorkoutHasItsOwnState() throws {
        let entries = [
            try plan("2026-12-22", nil, "completed"), try plan("2026-12-22", "run", "skipped"),
            try plan("2026-12-22", "bike", "skipped", replaced: true), try plan("2026-12-22", "swim", "planned"),
        ]
        let marks = CalendarDays.marks(entries, date: d("2026-12-22"), today: d("2026-12-23"), done: [:])
        #expect(marks.map(\.type) == ["strength", "run", "swim"])
        // A planned day that went by counts as skipped.
        #expect(marks.map(\.state) == [.done, .skipped, .skipped])
        let ahead = CalendarDays.marks([entries[3]], date: d("2026-12-22"), today: d("2026-12-22"), done: [:])
        #expect(ahead.map(\.state) == [.ahead])
        #expect(CalendarDays.spoken(marks) == "Lifting done, Run skipped, Swim skipped")
    }

    @Test func heatMapLevelsAndMonths() throws {
        let training = CalendarTraining(
            from: d("2026-11-23"), to: d("2026-12-27"),
            days: [
                .init(date: d("2026-11-23"), doneS: 1800), .init(date: d("2026-12-01"), doneS: 3600),
                .init(date: d("2026-12-22"), doneS: 7200),
            ], daysPerWeek: 4.8, weeksInARow: 1, goalDays: 4)
        let map = try #require(CalendarHeatMap(training, today: d("2026-12-23")))
        #expect(map.columns.map(\.month) == [nil, nil, "Dec", nil, nil])
        #expect(map.columns[0].levels.first == 1)
        #expect(map.columns[1].levels[1] == 2)
        #expect(map.columns[4].levels == [0, 4, 0, nil, nil, nil, nil])
        #expect(Array(map.columns[4].readings.prefix(4)) == ["Mon 21 Dec · Rest", "Tue 22 Dec · 2h 00m", "Wed 23 Dec · Rest", nil])
        #expect(map.columns[0].readings.first == "Mon 23 Nov · 30m")
        #expect(map.rowLabel == "week in a row, 4+ days")
        #expect([0, 60, 2700, 4500, 7200].map { CalendarHeatMap.level($0) } == [0, 1, 2, 3, 4])
    }

    @Test func ranges() {
        #expect(CalendarText.longWeekRange(d("2026-12-21"), d("2026-12-27")) == "21 to 27 December")
        #expect(CalendarText.longWeekRange(d("2026-12-28"), d("2027-01-03")) == "28 December to 3 January")
        #expect(CalendarText.popupTitle(d("2026-12-23")) == "Wednesday 23")
    }

    @Test func rowsSayHowLongAndHowTheyStand() throws {
        let view = try decodeFixture(CalendarViewData.self, "calendar-week")
        let week = try #require(CalendarWeekSummary(date: view.date, today: view.today, view: view, review: []))
        let rows = week.days.flatMap { $0.entries?.rows ?? [] }
        #expect(rows.contains { $0.mark == .done && $0.length != nil })
        #expect(rows.filter { $0.mark == .skipped }.allSatisfy { $0.trailing == "Skipped" || $0.trailing == "Missed" })
        let days = try (0..<7).map { try CalendarMath.addDays(view.from, $0) }
        #expect(CalendarTotals.text(view, days: days)?.contains(" of ") == true)
    }
}
