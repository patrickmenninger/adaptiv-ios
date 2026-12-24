import Foundation
import Testing

@testable import AdaptivKit

struct WidgetExtrasTests {
    private func d(_ text: String) -> CalendarDate { CalendarDate(text)! }

    private func extras() throws -> WidgetExtras {
        WidgetExtras(
            home: try decodeFixture(HomeViewData.self, "home"), goal: try decodeFixture(GoalViewData.self, "goal-with-plan"),
            training: try decodeFixture(CalendarViewData.self, "calendar-month").training, old: nil)
    }

    @Test func survivesTheFile() throws {
        let extras = try extras()
        let snapshot = WidgetSnapshot(
            week: try decodeFixture(WeekSummaryViewData.self, "week-summary"), timezone: "America/New_York", extras: extras)
        #expect(WidgetSnapshot.decode(try snapshot.encoded()) == snapshot)
        #expect(extras.morning?.workouts.map(\.title) == ["Upper Body Strength", "Easy Run, Zone 2"])
        #expect(extras.morning?.workouts.first?.time == "6:30 AM")
        #expect(extras.morning?.workouts.first?.detail == "75 min, 18 sets")
        #expect(extras.goal?.phase == "Build" && extras.goal?.weeks.isEmpty == false)
    }

    /// A snapshot written before these widgets existed is still this week's.
    @Test func anOlderFileIsStillRead() throws {
        let week = try decodeFixture(WeekSummaryViewData.self, "week-summary")
        let data = try WidgetSnapshot(week: week, timezone: "UTC").encoded()
        #expect(!String(decoding: data, as: UTF8.self).contains("extras"))
        #expect(WidgetSnapshot.decode(data)?.extras == nil)
    }

    @Test func whatCouldNotBeReadStays() throws {
        let old = try extras()
        #expect(WidgetExtras(home: nil, goal: nil, training: nil, old: old) == old)
    }

    @Test func daysToGo() throws {
        let goal = try #require(try extras().goal)
        #expect(DaysToGo(goal, today: d("2026-12-22"))?.number == "69")
        #expect(DaysToGo(goal, today: d("2027-02-28"))?.words == "day to go")
        #expect(DaysToGo(goal, today: d("2027-03-01"))?.words == "it is today")
        #expect(DaysToGo(goal, today: d("2027-03-02")) == nil)
        #expect(DaysToGo(nil, today: d("2026-12-22")) == nil)
    }

    @Test func consistency() throws {
        let training = WidgetExtras.Training(
            from: d("2026-12-07"),
            days: [
                .init(date: d("2026-12-20"), doneS: 600), .init(date: d("2026-12-21"), doneS: 1800),
                .init(date: d("2026-12-22"), doneS: 7200),
            ], daysPerWeek: 4.8, weeksInARow: 16, goalDays: 4)
        let shown = try #require(Consistency(training, today: d("2026-12-23")))
        #expect(shown.columns.count == 3 && shown.thisWeek == 2 && shown.weeksInARow == "16")
        // The new week starts empty, without a new file.
        #expect(Consistency(training, today: d("2026-12-28"))?.thisWeek == 0)
        #expect(Consistency(nil, today: d("2026-12-23")) == nil)
    }
}
