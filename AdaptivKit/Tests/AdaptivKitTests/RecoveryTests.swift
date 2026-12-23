import Foundation
import Testing

@testable import AdaptivKit

/// Ports of the web app's `domain/recovery/*.test.ts` for what the app calculates itself, and checks
/// of the page against the recorded answers.

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }
private func instant(_ text: String) -> Instant { Instant(text)! }
private func points(_ values: [Double?]) -> [RecoveryDayPoint] {
    values.enumerated().map { RecoveryDayPoint(date: day("2026-12-0\($0.offset + 1)"), value: $0.element) }
}
private func line(_ values: [Double?], unit: String = "", decimals: Int = 0) -> RecoveryTrend {
    RecoveryTrend(id: "t", title: "T", unit: unit, decimals: decimals, points: points(values))
}
private func month() throws -> RecoveryViewData { try decodeFixture(RecoveryViewData.self, "recovery-30") }
private func page(_ change: (inout [String: Any]) -> Void) throws -> RecoveryPage {
    RecoveryPage(try decoded(RecoveryViewData.self, from: edited("recovery-30", change)))
}
private func loadChart(_ days: [(Double?, Int)]) throws -> RecoveryLoadChart {
    let data = try edited("recovery-garmin-30") {
        $0["load"] = days.enumerated().map { index, item -> [String: Any] in
            ["date": "2026-12-0\(index + 1)", "value": item.0.map { $0 as Any } ?? NSNull(), "count": item.1]
        }
    }
    return RecoveryLoadChart(try decoded(RecoveryGarminViewData.self, from: data))
}

@Suite struct RecoverySeriesTests {
    @Test func oneEntryPerDate() {
        let series = RecoverySeries.daily(
            [(day("2026-10-02"), 0), (day("2026-10-03"), nil), (day("2026-10-04"), 5)],
            from: day("2026-10-01"), to: day("2026-10-04"))
        #expect(series.map(\.value) == [nil, 0, nil, 5])
        #expect(series.map(\.date.description) == ["2026-10-01", "2026-10-02", "2026-10-03", "2026-10-04"])
    }

    @Test func coverage() {
        let some = RecoverySeries.coverage(points([2, nil, 4]))
        #expect(some == RecoveryCoverage(average: 3, daysWithData: 2, days: 3))
        #expect(RecoverySeries.coverage(points([nil])) == RecoveryCoverage(average: nil, daysWithData: 0, days: 1))
    }

    @Test func gapsBreakTheLineAndALoneDayIsAPoint() {
        let runs = RecoverySeries.runs(points([1, nil, 2, 3]))
        #expect(runs.map { $0.map(\.position) } == [[0], [2, 3]])
        #expect(RecoverySeries.runs(points([nil])).isEmpty)
    }

    @Test func localClock() {
        #expect(RecoveryText.localClock(instant("2026-10-22T02:41:00.000Z"), offsetMinutes: -240) == "10:41 PM")
        // The night the clocks go back.
        #expect(RecoveryText.localClock(instant("2026-11-01T04:30:00.000Z"), offsetMinutes: -240) == "12:30 AM")
        #expect(RecoveryText.localClock(instant("2026-11-01T11:30:00.000Z"), offsetMinutes: -300) == "6:30 AM")
    }

    @Test func durations() {
        #expect(RecoveryText.hoursMinutes(6 * 3600 + 48 * 60) == "6h 48m")
        #expect(RecoveryText.hoursMinutes(38 * 60) == "38m")
        #expect(RecoveryText.hoursMinutes(nil) == "—")
        #expect(RecoveryText.stageHoursMinutes(4920) == "1:22")
        #expect(RecoveryText.stageHoursMinutes(nil) == "—")
    }

    @Test func rangeLabels() {
        #expect(RecoveryRange.allCases.map(RecoveryText.rangeLabel) == ["W", "M", "3M"])
    }

    @Test func nightRange() {
        func night(_ wake: String, _ start: String?, _ offset: Int?) -> String {
            RecoveryText.nightRange(wakeDate: day(wake), start: start.map(instant), startOffsetMinutes: offset)
        }
        #expect(
            RecoveryText.localDate(instant("2026-12-08T03:31:00Z"), offsetMinutes: -300) == day("2026-12-07"))
        #expect(night("2026-12-08", "2026-12-08T03:31:00Z", -300) == "Night of Mon 7 → Tue 8 Dec")
        #expect(night("2026-12-01", "2026-12-01T03:00:00Z", -300) == "Night of Mon 30 Nov → Tue 1 Dec")
        #expect(night("2026-12-08", nil, nil) == "Night ending Tue 8 Dec")
        #expect(night("2026-12-08", "2026-12-08T03:31:00Z", nil) == "Night ending Tue 8 Dec")
        #expect(night("2026-12-08", "2026-12-08T06:30:00Z", -300) == "Night of Tue 8 Dec")
    }

    @Test func dayOverDay() {
        #expect(abs(RecoveryText.dayOverDay(110, 100)! - 10) < 0.001)
        #expect(abs(RecoveryText.dayOverDay(90, 100)! + 10) < 0.001)
        #expect(RecoveryText.dayOverDay(0, 50) == -100)
        #expect(RecoveryText.dayOverDay(nil, 100) == nil)
        #expect(RecoveryText.dayOverDay(100, nil) == nil)
        #expect(RecoveryText.dayOverDay(100, 0) == nil)
        #expect(RecoveryText.dayOverDay(.nan, 10) == nil)
        #expect(
            RecoveryText.change(0.1)
                == RecoveryText.Change(text: "0%", spoken: "no change from the previous day (calculated)"))
        #expect(
            RecoveryText.change(12.5)
                == RecoveryText.Change(text: "▲ 13%", spoken: "up 13% from the previous day (calculated)"))
        #expect(
            RecoveryText.change(-4.6)
                == RecoveryText.Change(text: "▼ 5%", spoken: "down 5% from the previous day (calculated)"))
    }

    @Test func prettyEnum() {
        #expect(RecoveryText.prettyEnum("BALANCED") == "Balanced")
        #expect(RecoveryText.prettyEnum("NO_STATUS") == "No status")
        #expect(RecoveryText.prettyEnum(nil) == nil)
    }
}

@Suite struct RecoveryChartTests {
    @Test func tips() {
        #expect(line([nil, nil, 7.25], unit: "h", decimals: 1).tip(at: 2) == "Thu, Dec 3 · 7.3 h")
        #expect(line([nil, nil, 0]).tip(at: 2) == "Thu, Dec 3 · 0")
        #expect(line([nil, nil, nil], unit: "ms").tip(at: 2) == "Thu, Dec 3 · No data")
        #expect(line([1]).tip(at: 3) == nil)
    }

    @Test func loadTips() throws {
        let chart = try loadChart([(81.6, 1), (120, 2), (nil, 0)])
        #expect(chart.tip(at: 0) == "Tue, Dec 1 · 1 activity · 82")
        #expect(chart.tip(at: 1) == "Wed, Dec 2 · 2 activities · 120")
        #expect(chart.tip(at: 2) == "Thu, Dec 3 · 0 activities · No data")
    }

    @Test func loadTexts() throws {
        let chart = try loadChart([(100, 2), (nil, 1), (0, 1)])
        #expect(chart.caption == "Daily sum (calculated from Garmin training load) · 2 of 3 days with training load")
        #expect(chart.summary == "Training load, daily: max 100, 2 of 3 days with training load, 4 activities")
        // No bar for the day without a load, a sliver for a stored zero.
        #expect(chart.bars.map(\.position) == [0, 2])
        #expect(chart.bars[1].value > 0)
        let none = try loadChart([(nil, 1)])
        #expect(!none.hasData)
        #expect(none.emptyText == "No training load in this range (0 of 1 days with training load; 1 activity).")
    }

    @Test func trendTexts() {
        let trend = line([60, nil, 70], unit: "ms")
        #expect(trend.averageText == "Average (calculated): 65 ms · 2 of 3 days with data")
        #expect(trend.summary == "T, daily: min 60, max 70, average 65 ms, 2 of 3 days with data")
        #expect(trend.maxText == "70" && trend.minText == "60")
        #expect(line([50]).averageText == "Average (calculated): 50 · 1 of 1 days with data")
        #expect(line([50, 50]).minText == nil)
        #expect(line([50]).domain.lowerBound < 50 && line([50]).domain.upperBound > 50)
        let empty = line([nil, nil])
        #expect(!empty.hasData && empty.averageText == nil)
        #expect(empty.emptyText == "No data in this range (0 of 2 days with data).")
        #expect(line([1, 2, 3, 4, 5]).ticks.map(\.position) == [0, 2, 4])
        #expect(line([1]).ticks.map(\.position) == [0])
        #expect(trend.position(nearest: -0.4) == 0 && trend.position(nearest: 9) == 2)
    }

    @Test func hrvBars() throws {
        let view = try month()
        let hrv = RecoveryPage(view).hrv
        #expect(hrv.points.count == 30)
        #expect(hrv.bars.filter(\.isLatest).map(\.position) == [29])
        #expect(hrv.bars.count == hrv.points.filter { $0.value != nil }.count)
        #expect(hrv.band == 55...71)
        #expect(hrv.domain.lowerBound == 0)
        #expect(hrv.baselineText == "Baseline 55–71")
        #expect(hrv.value == "66" && hrv.unit == "ms · Balanced" && hrv.staleText == nil)
        #expect(hrv.initials == nil)
        #expect(
            hrv.summary.hasPrefix("Overnight HRV per day, Tue, Nov 24 to Wed, Dec 23, ")
                && hrv.summary.hasSuffix("shaded band is Garmin's baseline 55 to 71"))
        let inverted = try page {
            edit(&$0, "latest") { edit(&$0, "hrv.baseline_balanced_low") { $0["value"] = 90 } }
        }
        #expect(inverted.hrv.band == nil)
    }
}

@Suite struct RecoveryPageTests {
    /// Each chart against the JSON itself, over the last 14 days.
    @Test func seededSeriesEqualTheView() throws {
        let object = try #require(try JSONSerialization.jsonObject(with: fixture("recovery-30")) as? [String: Any])
        let rows = try #require(object["rows"] as? [[String: Any]])
        let sleeps = try #require(object["sleeps"] as? [[String: Any]])
        let trends = RecoveryPage(try month()).trends
        let dates = try (10...23).map { try #require(CalendarDate("2026-12-\($0)")) }
        #expect(trends.map(\.id) == [
            "sleep.duration", "sleep.score", "hrv.overnight_avg", "rhr.daily", "body_battery.at_wake",
            "stress.avg",
        ])
        for trend in trends {
            #expect(trend.points.count == 30)
            let shown = Array(trend.points.suffix(14))
            #expect(shown.map(\.date) == dates)
            for point in shown {
                let recorded: Double?
                if trend.id == "sleep.duration" {
                    let night = sleeps.first { $0["calendar_date"] as? String == point.date.description }
                    recorded = (night?["total_sleep_s"] as? NSNumber).map { $0.doubleValue / 3600 }
                } else {
                    let row = rows.first {
                        $0["metric_key"] as? String == trend.id
                            && $0["calendar_date"] as? String == point.date.description
                    }
                    recorded = (row?["value"] as? NSNumber)?.doubleValue
                }
                #expect(point.value == recorded, "\(trend.id) on \(point.date)")
            }
        }
    }

    @Test func theNightWithoutSleepIsAGap() throws {
        let trends = RecoveryPage(try month()).trends
        for id in ["sleep.duration", "sleep.score"] {
            let trend = try #require(trends.first { $0.id == id })
            let point = try #require(trend.points.first { $0.date == day("2026-12-18") })
            #expect(point.value == nil)
            #expect(!trend.runs.joined().contains { trend.points[$0.position].date == day("2026-12-18") })
        }
    }

    /// The night began on the evening of the 22nd and belongs to the 23rd.
    @Test func anOvernightSleepSitsOnItsWakeUpDate() throws {
        let view = try month()
        let night = try #require(view.latestSleep)
        let offset = try #require(night.extraMetrics.utcOffsetStartMin)
        let start = try #require(night.sleepStart)
        #expect(RecoveryText.localDate(start, offsetMinutes: offset) == day("2026-12-22"))
        let page = RecoveryPage(view)
        #expect(page.subtitle == "Night of Tue 22 → Wed 23 Dec · Garmin")
        let duration = try #require(page.trends.first)
        #expect(duration.points.last?.date == day("2026-12-23"))
        #expect(duration.points.last?.value == 24660.0 / 3600)
    }

    @Test func seededTexts() throws {
        let page = RecoveryPage(try month())
        #expect(!page.isEmpty)
        #expect(page.trendsNote == "Tue, Nov 24 to Wed, Dec 23. A day without data is a gap, not zero.")
        let sleep = try #require(page.sleep)
        #expect(sleep.scoreText == "Sleep score 76 · Fair")
        #expect(sleep.duration == "6h 51m")
        #expect(sleep.change?.note == "(▼ 6% vs previous day, calculated)")
        #expect(sleep.stagesLabel == "Garmin sleep stages: Deep 1:04, Light 4:05, REM 1:42, Awake 0:28")
        #expect(sleep.stagesSummary == "Deep 1:04 · Light 4:05 · REM 1:42")
        #expect(sleep.bed == "10:26 PM" && sleep.wake == "5:45 AM" && sleep.naps == nil)
        #expect(page.tiles.map(\.value) == ["51", "51", "34"])
        #expect(page.tiles[1].detail == "at wake · high 59")
        #expect(page.tiles[2].detail == "daily avg")
        #expect(page.tiles[0].detail.hasPrefix("bpm · 7-day avg "))
        #expect(page.today.count == 9)
        #expect(page.today[2].value == "55–71 ms" && page.today[2].date == "Wed, Dec 23")
        #expect(page.today[8].value == "14.4 brpm")
        #expect(page.today[0].change != nil)
    }

    @Test func noSleep() throws {
        let page = try page { $0["latestSleep"] = NSNull() }
        #expect(page.sleep == nil && !page.isEmpty)
        #expect(page.subtitle == "Garmin sleep and recovery")
        #expect(page.hrv.staleText == nil)
    }

    @Test func nothingAtAll() throws {
        let page = try page {
            $0["latestSleep"] = NSNull()
            $0["latest"] = [String: Any]()
        }
        #expect(page.isEmpty)
    }

    @Test func noScoreStagesOrOffsets() throws {
        let page = try page {
            edit(&$0, "latestSleep") {
                for key in ["source_sleep_score", "deep_s", "light_s", "rem_s", "awake_s", "total_sleep_s"] {
                    $0[key] = NSNull()
                }
                $0["extra_metrics"] = [String: Any]()
                $0["nap_s"] = 0
            }
            edit(&$0, "latest") { $0.removeValue(forKey: "sleep.score") }
        }
        let sleep = try #require(page.sleep)
        #expect(sleep.scoreText == "Sleep score: no data")
        #expect(sleep.duration == "—" && sleep.change == nil)
        #expect(sleep.stages.isEmpty && sleep.bed == nil && sleep.wake == nil)
        #expect(sleep.naps == "Naps: none")
        #expect(page.subtitle == "Night ending Wed 23 Dec · Garmin")
    }

    @Test func missingBaselineAndMetrics() throws {
        let page = try page {
            edit(&$0, "latest") {
                $0.removeValue(forKey: "hrv.baseline_balanced_low")
                $0.removeValue(forKey: "rhr.daily")
                edit(&$0, "stress.avg") { $0["calendar_date"] = "2026-12-20" }
            }
        }
        #expect(page.hrv.band == nil && page.hrv.baselineText == nil)
        #expect(!page.hrv.summary.contains("baseline"))
        #expect(page.trends.allSatisfy { $0.band == nil })
        #expect(page.today[2].value == nil && page.today[2].date == nil)
        #expect(page.tiles[0].value == nil && page.tiles[0].detail == "no data")
        #expect(page.tiles[2].detail == "daily avg · 20 Dec")
    }

    @Test func noLoad() throws {
        let data = try edited("recovery-garmin-30") {
            editEach(&$0, "load") { $0["value"] = NSNull() }
        }
        let chart = RecoveryLoadChart(try decoded(RecoveryGarminViewData.self, from: data))
        #expect(!chart.hasData && chart.bars.isEmpty)
    }
}

@Suite struct RecoveryStateTests {
    private func answer(_ name: String) throws -> RecoveryViewData {
        try decodeFixture(RecoveryViewData.self, name)
    }

    private func fetched(_ name: String) throws -> ViewEvent<RecoveryViewData> {
        .fetched(try answer(name), savedAt: Date())
    }

    private let failure = UserFacingError(title: "No", message: "No", isRetryable: true)

    @Test func thePreviousRangeStaysWithItsOwnDates() throws {
        var state = RecoveryState()
        state.apply(try fetched("recovery-30"), request: state.begin())
        state.select(.week)
        let week = state.begin()
        state.apply(.fetching, request: week)
        #expect(state.range == .week && state.content?.value.range == 30)
        state.apply(try fetched("recovery-7"), request: week)
        #expect(state.content?.value.range == 7)
    }

    @Test func aLateAnswerForAnotherRangeIsDropped() throws {
        var state = RecoveryState()
        let month = state.begin()
        state.select(.week)
        let week = state.begin()
        state.apply(try fetched("recovery-7"), request: week)
        state.apply(try fetched("recovery-30"), request: month)
        #expect(state.content?.value.range == 7)
    }

    @Test func aFailedRangeShowsItsErrorNotTheOldNumbers() throws {
        var state = RecoveryState()
        state.apply(try fetched("recovery-30"), request: state.begin())
        state.select(.week)
        let week = state.begin()
        state.apply(.failed(failure), request: week)
        #expect(state.content == nil && state.error == failure)
        state.apply(.fetching, request: state.begin())
        #expect(state.content == nil)
    }

    @Test func aFailureKeepsTheSameRangesContent() throws {
        var state = RecoveryState()
        state.apply(try fetched("recovery-30"), request: state.begin())
        state.apply(.failed(failure), request: state.begin())
        #expect(state.content != nil && state.error == failure)
        state.reset()
        #expect(state.content == nil && state.range == .month)
    }
}
