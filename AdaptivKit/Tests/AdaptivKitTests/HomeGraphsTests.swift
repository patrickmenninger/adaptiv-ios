import Foundation
import Testing

@testable import AdaptivKit

struct HomeGraphsTests {
    private func week() throws -> HomeGraphs { HomeGraphs(try decodeFixture(RecoveryViewData.self, "recovery-7")) }

    @Test func sevenDaysEndingToday() throws {
        let graphs = try week()
        #expect(graphs.days.map(\.letter) == ["T", "F", "S", "S", "M", "T", "W"])
        #expect(graphs.days.filter(\.isToday).map(\.date) == [CalendarDate("2026-12-23")!])
        for count in [graphs.nights.count, graphs.hrv.count, graphs.restingHeartRate.count, graphs.battery.count] {
            #expect(count == 7)
        }
    }

    @Test func aNightWithoutDataIsAGap() throws {
        let graphs = try week()
        // 18 December has no recording.
        #expect(graphs.nights[1] == nil)
        #expect(graphs.restingHeartRate[1] == nil)
        #expect(graphs.battery[1] == nil)
        #expect(graphs.spokenSleep.contains("no data"))
    }

    @Test func valuesAreGarminsOwn() throws {
        let graphs = try week()
        #expect(graphs.nights[0]?.stages.first == .init(stage: .deep, seconds: 5087))
        #expect(graphs.nights[0]?.stages.map(\.stage) == [.deep, .light, .rem, .awake])
        #expect(graphs.battery.last == .init(top: 51, bottom: 19))
        #expect(graphs.batteryText == "51 at wake, 19 lowest")
        #expect(graphs.hrvBand == 55...71)
        #expect(graphs.hrvText == "Typical 55 to 71 ms")
        #expect(graphs.sleepText == "7h 08m average")
    }

    @Test func aHeldFingerReadsTheDay() throws {
        let graphs = try week()
        #expect(graphs.batteryReading(6) == "Wed 23 Dec · 51 at wake, 19 lowest")
        #expect(graphs.stageTime(.deep, night: 0) == "1:25")
        for text in [graphs.sleepReading(1), graphs.restingReading(1), graphs.batteryReading(1)] {
            #expect(text == "Fri 18 Dec · No data")
        }
        #expect(graphs.stageTime(.deep, night: 1) == nil)
    }

    @Test func aScaleIsNeverFlat() {
        #expect(HomeGraphs.scale([nil, nil]) == nil)
        #expect(HomeGraphs.scale([50, 50]) == 49...51)
        let scale = HomeGraphs.scale([48], band: 52...64)
        #expect(scale?.contains(48) == true && scale?.contains(64) == true)
    }
}

struct GoalBuildPageTests {
    private func page(_ build: Any) throws -> GoalBuildPage {
        let data = try edited("goal-with-plan") {
            $0["build"] = build
            $0["thisWeek"] = ["plannedS": 27300, "doneS": 7800]
        }
        return GoalBuildPage(try decoded(GoalViewData.self, from: data))
    }

    private func week(_ start: String, _ state: String, _ planned: Any, _ done: Int) -> [String: Any] {
        ["weekStart": start, "state": state, "plannedS": planned, "doneS": done]
    }

    @Test func barsShareOneScaleAndAnOpenWeekIsNotZero() throws {
        let page = try page([
            "kind": "month",
            "groups": [
                ["key": "2026-12", "label": "Dec", "weeks": [week("2026-12-14", "past", 3600, 7200), week("2026-12-21", "current", 3600, 0)]],
                ["key": "2027-01", "label": "Jan", "weeks": [week("2026-12-28", "future", NSNull(), 0)]],
            ],
        ])
        #expect(page.thisWeek == "2h 10m of 7h 35m")
        #expect(page.groups.map(\.isCurrent) == [true, false])
        #expect(page.groups[0].weeks.map(\.done) == [1, 0])
        #expect(page.groups[0].weeks.map(\.planned) == [0.5, 0.5])
        #expect(page.groups[1].weeks[0].planned == nil)
        #expect(page.hasUnplanned)
        let weeks = page.groups.flatMap(\.weeks)
        #expect(weeks.map(\.name) == ["Week of 14 Dec", "Week of 21 Dec", "Week of 28 Dec"])
        #expect(weeks.map(\.time) == ["2h 00m of 1h 00m", "0m of 1h 00m", "Not planned yet"])
        #expect(page.plannedTo == "Planned to 27 Dec")
    }

    @Test func aServerWithoutBuildStillShowsTheGoal() throws {
        var view = try #require(JSONSerialization.jsonObject(with: fixture("goal-with-plan")) as? [String: Any])
        view["build"] = nil
        view["thisWeek"] = nil
        let page = GoalBuildPage(try decoded(GoalViewData.self, from: JSONSerialization.data(withJSONObject: view)))
        #expect(!page.name.isEmpty)
        #expect(page.groups.isEmpty)
        #expect(page.stops.allSatisfy { !$0.remaining.isEmpty })
    }

    @Test func remainingTime() {
        #expect([0, 1, 13, 14, 45].map(GoalBuildPage.remaining) == ["today", "tomorrow", "in 13 days", "in 2 weeks", "in 6 weeks"])
    }
}
