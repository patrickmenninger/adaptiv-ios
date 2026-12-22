import Foundation
import Testing

@testable import AdaptivKit

private func home(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> HomeViewData {
    try decodeHome(edited("home", change))
}

/// What Home shows for the recorded answer, and for the gaps it does not have.
@Suite struct HomeSummaryTests {
    @Test func header() throws {
        let view = try home()
        let header = HomeHeaderSummary(view, now: Instant("2026-12-22T13:00:00Z")!.date)
        #expect(header.date == "TUE 22 DEC")
        #expect(header.title == "Morning, Alex")
        #expect(header.initial == "A")
        let nameless = HomeHeaderSummary(
            try home { $0["displayName"] = NSNull() }, now: Instant("2026-12-22T23:30:00Z")!.date)
        #expect(nameless.title == "Evening")
        #expect(nameless.initial == nil)
    }

    @Test func recovery() throws {
        guard case .reading(let reading) = RecoverySummary(try home()) else {
            Issue.record("No reading")
            return
        }
        #expect(reading.olderNight == nil)
        #expect(reading.score == "75")
        #expect(reading.qualifier == "Fair")
        #expect(reading.asleep == "7h 17m")
        #expect(reading.delta == "+20m")
        #expect(reading.deltaIsUp)
        #expect(reading.hrv == "63")
        #expect(reading.restingHeartRate == "51")
        #expect(
            reading.accessibilityLabel
                == "Garmin sleep score 75 out of 100, Fair. 7h 17m asleep (Garmin). HRV 63 ms (Garmin). "
                + "resting heart rate 51 bpm (Garmin). +20m compared with your previous 7 nights (calculated). "
                + "Open recovery.")
    }

    @Test func recoveryWithMissingValues() throws {
        let view = try home { view in
            edit(&view, "recovery") {
                $0["sleepScore"] = NSNull()
                $0["sleepDuration_s"] = NSNull()
                $0["hrv_ms"] = NSNull()
                $0["wakeDate"] = "2026-12-21"
            }
            view["night"] = NSNull()
        }
        guard case .reading(let reading) = RecoverySummary(view) else {
            Issue.record("No reading")
            return
        }
        #expect(reading.olderNight == "Night of Dec 21")
        #expect(reading.score == nil)
        #expect(reading.scoreFraction == nil)
        #expect(reading.asleep == nil)
        #expect(reading.delta == nil)
        #expect(reading.hrv == nil)
        #expect(reading.restingHeartRate == nil)
        #expect(
            reading.accessibilityLabel
                == "Garmin sleep score: no data. time asleep: no data. HRV: no data. resting heart rate: no data. "
                + "Open recovery.")
    }

    @Test func recoveryMessages() throws {
        #expect(
            RecoverySummary(try home { $0["recovery"] = ["state": "no_data"] })
                == .message("Connect Garmin in Integrations to see sleep and recovery.", .integrations))
        #expect(
            RecoverySummary(try home { $0["recovery"] = NSNull() })
                == .message("Could not load recovery data.", nil))
        let stale = try home { view in
            edit(&view, "recovery") {
                $0["state"] = "stale"
                $0["lastDataDate"] = "2026-12-18"
            }
        }
        #expect(
            RecoverySummary(stale)
                == .message("Recent Garmin data not available yet. Last data: Dec 18.", .recovery))
    }

    @Test func todayRows() throws {
        let today = TodaySummary(try home())
        #expect(today.countText == "2 planned")
        #expect(today.generalNote?.label == "2 coach notes, caution — open Coach")
        #expect(today.rows.count == 2)
        let lift = today.rows[0]
        #expect(lift.type == "strength")
        #expect(lift.time == Time12(time: "6:30", period: "AM"))
        #expect(lift.detail == "Bench Press · Barbell Row · Pull-ups · Dumbbell Shoulder Press · +2")
        #expect(lift.planned == "75 min")
        #expect(lift.status == "Planned")
        #expect(lift.strip == nil)
        let run = today.rows[1]
        #expect(run.type == "run")
        #expect(run.detail == "Run")
        #expect(run.strip == [TodayRowSummary.StripPart(seconds: 3300, opacity: 1)])
        #expect(run.accessibilityLabel == "6:00 PM, Easy Run, Zone 2, Run, 55 min, Planned")
    }

    @Test func runningRow() throws {
        let view = try home { view in
            editFirst(&view, "todays") {
                $0["status"] = "in_progress"
                $0["startedAt"] = "2026-12-22T11:30:00Z"
                $0["exercisesDone"] = ["done": 2, "total": 6]
                $0["adhoc"] = true
                $0["scheduledTime"] = NSNull()
                $0["exerciseNames"] = NSNull()
            }
            view["underway"] = 1
        }
        let today = TodaySummary(view)
        #expect(today.countText == "1 planned · 1 unplanned · 1 underway")
        let row = today.rows[0]
        #expect(row.isLive)
        #expect(row.detail == "Strength · 75 min · 6 exercises")
        #expect(row.progress?.text == "2 of 6 done")
        #expect(
            row.accessibilityLabel
                == "No time set, Upper Body Strength, in progress, started 6:30 AM, "
                + "Strength · 75 min · 6 exercises, Unplanned, 2 of 6 done")
    }

    @Test func week() throws {
        let week = WeekSummary(try home())
        #expect(week.range == "21–27 Dec")
        #expect(week.rows.map(\.label) == ["Run", "Swim", "Bike", "Lifting"])
        #expect(week.rows[0].value == "0 km")
        #expect(week.rows[0].detail == "0/4")
        #expect(week.rows[1].value == "3,400")
        #expect(week.rows[1].detail == "/ 3,500 m")
        #expect(week.rows[1].accessibilityLabel == "Swim: 3,400 of 3,500 m planned, 1 of 2 workouts done")
        #expect(week.rows[3].value == "0")
        #expect(week.rows[3].detail == "/ 3")
        let unknown = WeekSummary(
            try home { view in edit(&view, "volume") { edit(&$0, "run") { $0["distanceM"] = NSNull() } } })
        #expect(unknown.rows[0].value == "—")
        #expect(unknown.rows[0].accessibilityLabel == "Run: 0 of 4 planned done")
    }

    @Test func goal() throws {
        let view = try home()
        let goal = GoalSummary(try #require(view.goal), today: view.today)
        #expect(goal.caption == "Half Ironman · primary")
        #expect(goal.subtitle == "Sun 28 Feb 2027")
        #expect(goal.days == "68")
        #expect(goal.daysUnit == "days to go")
        #expect(goal.passedText == "1 of 4 passed")
        #expect(goal.milestones[0].remaining == "Passed")
        #expect(goal.milestones[1].isNext)
        #expect(goal.milestones[1].remaining == "16 days")
        #expect(goal.milestones[1].detail == "7 Jan · Milestone")
    }

    @Test func savedCopyFromAnotherDayStaysHiddenWhileFetching() throws {
        var state = ViewState<HomeViewData>()
        let view = try home()
        let cached = CachedView(value: view, savedAt: Date(), isFresh: false, isFromAnotherDay: true)
        state.apply(.cached(cached))
        state.apply(.fetching)
        #expect(state.visibleContent == nil)
        #expect(state.isLoading)
        state.apply(.failed(UserFacingError(title: "No", message: "No.", isRetryable: true)))
        #expect(state.visibleContent?.value == view)
        #expect(!state.isLoading)
    }

    @Test func remoteStateTakesOnlyTheNewestAnswer() {
        var state = RemoteState<Int>()
        #expect(state.isLoading)
        let first = state.begin()
        let second = state.begin()
        state.succeed(2, request: second)
        state.succeed(1, request: first)
        #expect(state.value == 2)
        let third = state.begin()
        state.fail(UserFacingError(title: "No", message: "No.", isRetryable: true), request: third)
        #expect(state.value == 2)
        #expect(state.error != nil)
        let fourth = state.begin()
        state.reset()
        state.succeed(4, request: fourth)
        #expect(state.value == nil)
    }
}
