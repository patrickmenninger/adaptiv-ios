import Testing

@testable import AdaptivKit

private func d(_ text: String) -> CalendarDate { CalendarDate(text)! }
private typealias C = CalendarMath

/// Cases of `domain/calendar/dates.test.ts` (without `parseCalendarParams` and
/// `groupEntriesByDate`).
@Suite struct CalendarMathTests {
    private func week(_ date: String, _ start: WeekStart) throws -> [String] {
        let range = try C.weekRange(d(date), weekStart: start)
        return [range.start.description, range.end.description]
    }

    @Test func weekRange() throws {
        #expect(try week("2026-11-02", .monday) == ["2026-11-02", "2026-11-08"])
        #expect(try week("2026-11-08", .monday) == ["2026-11-02", "2026-11-08"])
        #expect(try week("2026-11-09", .monday)[0] == "2026-11-09")
        #expect(try week("2026-12-31", .monday) == ["2026-12-28", "2027-01-03"])
        #expect(try week("2027-01-01", .monday)[0] == "2026-12-28")
        #expect(try week("2026-03-08", .sunday) == ["2026-03-08", "2026-03-14"])
        #expect(try week("2026-11-01", .wednesday) == ["2026-10-28", "2026-11-03"])
        #expect(try week("2027-01-01", .wednesday) == ["2026-12-30", "2027-01-05"])
        #expect(try week("2026-12-29", .wednesday) == ["2026-12-23", "2026-12-29"])
    }

    @Test(arguments: WeekStart.allCases)
    func everyWeekStartAndWeekday(start: WeekStart) throws {
        for i in 0..<7 {
            let date = try C.addDays(d("2026-12-13"), i)
            let range = try C.weekRange(date, weekStart: start)
            #expect(range.start.weekday == start.rawValue)
            #expect(try C.addDays(range.start, 6) == range.end)
            #expect(range.start <= date && date <= range.end)
        }
    }

    @Test func weekStarts() {
        #expect(C.weekdayHeaders(weekStart: .monday, style: .short) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
        #expect(C.weekdayHeaders(weekStart: .sunday, style: .short) == ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"])
        #expect(C.weekdayHeaders(weekStart: .wednesday, style: .narrow) == ["W", "T", "F", "S", "S", "M", "T"])
        #expect(C.weekdayHeaders(weekStart: .monday, style: .narrow) == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(WeekStart(lenient: 0) == .sunday)
        #expect(WeekStart(lenient: 6) == .saturday)
        for bad: Double? in [7, -1, 1.5, nil, .nan] { #expect(WeekStart(lenient: bad) == .monday) }
        #expect(WeekStart.wednesday.name == "wednesday")
    }

    @Test func addDaysIgnoresDST() throws {
        #expect(try C.addDays(d("2026-03-07"), 1) == d("2026-03-08"))
        #expect(try C.addDays(d("2026-11-01"), -1) == d("2026-10-31"))
    }

    @Test(arguments: [("2028-02-15", "2028-02-29"), ("2026-06-10", "2026-06-30"), ("2026-02-10", "2026-02-28")])
    func monthGrid(date: String, lastDay: String) throws {
        for start in WeekStart.allCases {
            let weeks = try C.monthGrid(d(date), weekStart: start)
            let days = weeks.flatMap { $0 }
            #expect(weeks.allSatisfy { $0.count == 7 && $0[0].weekday == start.rawValue })
            #expect(days.contains(d(String(date.prefix(7)) + "-01")))
            #expect(days.contains(d(lastDay)))
            #expect(weeks.count <= 6)
        }
    }

    @Test func monthGridPadsOnlyAsNeeded() throws {
        #expect(try C.monthGrid(d("2026-06-10"), weekStart: .monday)[0][0] == d("2026-06-01"))
        #expect(try C.monthGrid(d("2026-02-10"), weekStart: .monday)[0][0] == d("2026-01-26"))
        #expect(try C.monthGrid(d("2026-02-10"), weekStart: .sunday)[0][0] == d("2026-02-01"))
        #expect(try C.monthGrid(d("2026-02-10"), weekStart: .wednesday)[0][0] == d("2026-01-28"))
    }

    @Test(arguments: [
        ("2027-01-31", 1, "2027-02-28"), ("2028-01-31", 1, "2028-02-29"), ("2026-01-15", -1, "2025-12-15"),
        ("0001-01-31", 1, "0001-02-28"), ("0050-12-15", 1, "0051-01-15"),
    ])
    func shiftMonth(date: String, months: Int, expected: String) throws {
        #expect(try C.shiftMonth(d(date), months) == d(expected))
    }

    @Test func range() throws {
        #expect(C.isCalendarDate(C.minDate))
        #expect(C.isCalendarDate(C.maxDate))
        for bad in ["9999-12-01", "9999-12-31", "0000-12-31", "0001-01-31", "2026-02-30"] {
            #expect(!C.isCalendarDate(bad))
        }
        for start in WeekStart.allCases {
            #expect(try C.weekRange(d(C.minDate), weekStart: start).start >= d("0001-01-01"))
            #expect(try C.weekRange(d(C.maxDate), weekStart: start).end <= d("9999-12-31"))
            #expect(try C.monthGrid(d(C.maxDate), weekStart: start).last!.last! <= d("9999-12-31"))
            #expect(try C.monthGrid(d(C.minDate), weekStart: start)[0][0] >= d("0001-01-01"))
        }
        #expect(throws: CalendarDateOutOfRange.self) { try C.addDays(d("9999-12-31"), 1) }
        #expect(throws: CalendarDateOutOfRange.self) { try C.addDays(d("0001-01-01"), -1) }
    }

    @Test(arguments: [
        (CalendarViewMode.week, "0001-02-01", nil, "0001-02-08"),
        (.week, "9999-11-28", "9999-11-21", nil),
        (.month, "9999-11-30", "9999-10-30", nil),
        (.month, "0001-02-15", nil, "0001-03-15"),
        (.week, "2026-12-03", "2026-11-26", "2026-12-10"),
    ] as [(CalendarViewMode, String, String?, String?)])
    func neighbours(view: CalendarViewMode, date: String, prev: String?, next: String?) {
        let result = C.neighbours(view, d(date))
        #expect(result.prev?.description == prev)
        #expect(result.next?.description == next)
    }
}
