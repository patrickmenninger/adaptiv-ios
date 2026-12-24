import Foundation
import Testing

@testable import AdaptivKit

private func d(_ text: String) -> CalendarDate { CalendarDate(text)! }
private let today = d("2026-12-22")

private func weekView() throws -> CalendarViewData { try decodeFixture(CalendarViewData.self, "calendar-week") }
private func monthView() throws -> CalendarViewData { try decodeFixture(CalendarViewData.self, "calendar-month") }
private func review() throws -> [GarminReviewViewData.Item] {
    try decodeFixture(GarminReviewViewData.self, "garmin-review").items
}

private func weekStarting(_ day: Int, _ name: String = "calendar-week") throws -> CalendarViewData {
    try decoded(CalendarViewData.self, from: edited(name) { $0["weekStart"] = day })
}

@Suite struct CalendarSummaryTests {
    @Test func weekHeader() throws {
        let header = CalendarHeaderSummary(.init(), view: try weekView())
        #expect(header.date == today)
        #expect(header.title == "21 – 27 December")
        #expect(header.previous == d("2026-12-15"))
        #expect(header.next == d("2026-12-29"))
        #expect(header.totals != nil)
    }

    @Test func headerBeforeAnythingIsKnown() {
        let header = CalendarHeaderSummary(.init(), view: nil)
        #expect(header.date == nil && header.title == nil && header.previous == nil && header.next == nil)
        let dated = CalendarHeaderSummary(.init(mode: .week, date: today), view: nil)
        #expect(dated.title == nil)
        #expect(dated.next == d("2026-12-29"))
        #expect(CalendarHeaderSummary(.init(mode: .month, date: today), view: nil).title == "December 2026")
    }

    @Test func limitsDisableTheArrows() {
        let first = CalendarHeaderSummary(.init(mode: .week, date: d("0001-02-01")), view: nil)
        #expect(first.previous == nil && first.next != nil)
        let last = CalendarHeaderSummary(.init(mode: .month, date: d("9999-11-30")), view: nil)
        #expect(last.next == nil && last.previous != nil)
    }

    @Test func totalsNeedTheWholeWeek() throws {
        let header = CalendarHeaderSummary(.init(mode: .week, date: d("2026-12-29")), view: try weekView())
        #expect(header.title == "28 Dec – 3 Jan")
        #expect(header.totals == nil)
    }

    @Test func weekOfTheRecordedAnswer() throws {
        let week = try #require(
            CalendarWeekSummary(date: today, today: today, view: try weekView(), review: try review()))
        #expect(week.days.map(\.weekday) == ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"])
        #expect(week.days.map(\.isToday) == [false, true, false, false, false, false, false])
        let monday = try #require(week.days.first?.entries)
        #expect(monday.rows.map(\.title) == ["Swim, Endurance", "Parity Recovery Spin"])
        #expect(monday.rows[0].status == .done)
        #expect(monday.rows[0].meta == "3,400 m · 1:01:40 · avg HR 127 · Garmin")
        #expect(monday.rows[1].status == .missed)
        #expect(monday.rows[1].meta == "9:00 AM · 30 min")
        #expect(monday.review.count == 2)
        #expect(week.days[1].entries?.rows.first?.isFaded == true)
        #expect(week.days[1].accessibilityLabel == "Tuesday, December 22, today")
        #expect(week.days.allSatisfy { $0.entries?.isRestDay == false })
    }

    @Test func daysOutsideTheRangeAreBlankNotRestDays() throws {
        let week = try #require(
            CalendarWeekSummary(date: d("2026-12-29"), today: today, view: try weekView(), review: try review()))
        #expect(week.days.count == 7)
        #expect(week.days.allSatisfy { $0.entries == nil })
    }

    @Test func aDayWithoutWorkoutsIsARestDay() throws {
        let view = try decoded(CalendarViewData.self, from: edited("calendar-week") { $0["entries"] = [[String: Any]]() })
        let week = try #require(CalendarWeekSummary(date: today, today: today, view: view, review: []))
        #expect(week.days.allSatisfy { $0.entries?.isRestDay == true })
        let unknown = try decoded(
            CalendarViewData.self,
            from: edited("calendar-week") { $0["entries"] = [["type": "brick", "date": "2026-12-22"]] })
        let other = try #require(CalendarWeekSummary(date: today, today: today, view: unknown, review: []))
        #expect(other.days[1].entries?.isRestDay == false)
        #expect(other.days[1].entries?.hasUnsupported == true)
    }

    @Test func sundayAndMondayWeeks() throws {
        let sunday = try weekStarting(0)
        let week = try #require(CalendarWeekSummary(date: today, today: today, view: sunday, review: []))
        #expect(week.days.first?.date == d("2026-12-20"))
        #expect(week.days.map(\.weekday).first == "SUN")
        // Sunday the 20th is not in the recorded Monday week.
        #expect(week.days.first?.entries == nil)
        #expect(CalendarHeaderSummary(.init(), view: sunday).title == "20 – 26 December")

        let monday = try #require(
            CalendarMonthSummary(date: today, today: today, view: try monthView(), review: []))
        #expect(monday.headers == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(monday.weeks.first?.first?.date == d("2026-11-30"))
        let sundayMonth = try #require(
            CalendarMonthSummary(date: today, today: today, view: try weekStarting(0, "calendar-month"), review: []))
        #expect(sundayMonth.headers == ["S", "M", "T", "W", "T", "F", "S"])
        #expect(sundayMonth.weeks.first?.first?.date == d("2026-11-29"))
        #expect(sundayMonth.weeks.first?.first?.state == nil)
        #expect(sundayMonth.weeks.allSatisfy { $0.count == 7 })
    }

    @Test func monthCellsOfTheRecordedAnswer() throws {
        let month = try #require(
            CalendarMonthSummary(date: today, today: today, view: try monthView(), review: try review()))
        let cells = Dictionary(month.weeks.joined().map { ($0.date, $0) }, uniquingKeysWith: { a, _ in a })
        #expect(
            cells[d("2026-12-01")]?.accessibilityLabel.hasPrefix("Tuesday, December 1, 2026, ") == true
                && cells[d("2026-12-01")]?.accessibilityLabel.hasSuffix(", goal date") == true)
        #expect(cells[d("2026-12-01")]?.state?.hasGoal == true)
        #expect(
            cells[today]?.accessibilityLabel.hasPrefix("Tuesday, December 22, 2026, today, ") == true
                && cells[today]?.accessibilityLabel.contains("1 Garmin activity to review") == true)
        #expect(cells[today]?.marks.allSatisfy { $0.state == .ahead } == true)
        #expect(cells[d("2026-12-18")]?.state?.fill == .done)
        #expect(cells[d("2026-11-30")]?.inMonth == false)
        #expect(cells[d("2026-12-21")]?.reviewCount == 2)
    }

    @Test func weekAnswerUnderAMonthGridLeavesTheRestBlank() throws {
        let month = try #require(
            CalendarMonthSummary(date: today, today: today, view: try weekView(), review: try review()))
        let loaded = month.weeks.joined().filter { $0.state != nil }.map(\.date.day)
        #expect(loaded == Array(21...27))
    }

    @Test func consistency() throws {
        guard case .figures(let figures) = CalendarConsistencySummary(view: try monthView(), today: today, isCurrent: true)
        else {
            Issue.record("Expected figures")
            return
        }
        #expect(figures.percent == "87%")
        #expect(figures.streak == "1 wk")
        #expect(figures.weeks.count == 12)
        #expect(figures.weeks.allSatisfy { $0.count == 7 })
        #expect(
            figures.accessibilityLabel
                == "Last 12 weeks, one square per day, Monday to Sunday: 77 of 89 planned sessions done")
        #expect(CalendarConsistencySummary(view: try weekView(), today: today, isCurrent: true) == .unavailable)
        #expect(CalendarConsistencySummary(view: try weekView(), today: today, isCurrent: false) == .loading)

        let nothingDue = try decoded(
            CalendarViewData.self,
            from: edited("calendar-month") { object in
                edit(&object, "insights") {
                    edit(&$0, "consistency") {
                        $0["percent"] = NSNull()
                        $0["streakCapped"] = true
                    }
                }
            })
        guard case .figures(let empty) = CalendarConsistencySummary(view: nothingDue, today: today, isCurrent: true)
        else {
            Issue.record("Expected figures")
            return
        }
        #expect(empty.percent == "—")
        #expect(empty.streak == "1+ wk")
    }

    @Test func daySheet() throws {
        let view = try monthView()
        let day = try #require(CalendarDaySummary(date: today, today: today, view: view, review: try review()))
        #expect(day.title == "Tuesday 22 Dec")
        #expect(day.line == "2 planned")
        #expect(day.chip == nil)
        #expect(day.rows.count == 2)
        #expect(day.review.count == 1)
        #expect(day.night?.map(\.value) == ["7h 17m", "75", "63 ms", "47"])

        let done = try #require(CalendarDaySummary(date: d("2026-12-15"), today: today, view: view, review: []))
        #expect(done.chip == .init(text: "Very hard · app estimate", isScored: true))
        let unscored = try #require(CalendarDaySummary(date: d("2026-12-18"), today: today, view: view, review: []))
        #expect(unscored.chip == .init(text: "Done · not scored", isScored: false))
        let partial = try #require(CalendarDaySummary(date: d("2026-12-06"), today: today, view: view, review: []))
        #expect(partial.night?.map(\.value) == ["—", "—", "58 ms", "—"])
        #expect(CalendarDaySummary(date: d("2026-12-01"), today: today, view: view, review: [])?.night == nil)
        #expect(CalendarDaySummary(date: d("2027-02-01"), today: today, view: view, review: []) == nil)
    }
}
