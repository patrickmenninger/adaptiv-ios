import Foundation
import Testing

@testable import AdaptivKit

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

private func instant(_ text: String) -> Date { Instant(text)!.date }

/// Cases of `home-tide.test.ts`, `today.test.ts` (days, volume), `plan-phases.test.ts`,
/// `review.test.ts` and `duration.test.ts` for what Home uses.
@Suite struct HomeTextTests {
    typealias H = HomeText

    @Test func dates() {
        #expect(H.weekRange(day("2026-11-30"), day("2026-12-06")) == "30 Nov – 6 Dec")
        #expect(H.weekRange(day("2026-12-07"), day("2026-12-13")) == "7–13 Dec")
        #expect(H.headerDate(day("2026-12-01")) == "TUE 1 DEC")
        #expect(H.dayMonth(day("2027-02-14"), withWeekday: true) == "Sun 14 Feb")
        #expect(H.dayMonth(day("2026-11-29")) == "29 Nov")
        #expect(H.dayMonth(day("2020-01-01"), withWeekday: true, currentYear: 2026) == "Wed 1 Jan 2020")
        #expect(H.dayMonth(day("2026-11-29"), currentYear: 2026) == "29 Nov")
        #expect(H.dayMonth(day("2027-02-14"), withWeekday: true, currentYear: 2026) == "Sun 14 Feb 2027")
        #expect(H.recoveryDay(day("2026-12-22")) == "Dec 22")
        #expect(H.daysUntil(day("2026-12-30"), day("2027-01-02")) == 3)
        #expect(H.daysUntil(day("2028-02-28"), day("2028-03-01")) == 2)
        #expect(H.daysUntil(day("2026-10-21"), day("2026-10-19")) == -2)
    }

    @Test func greetingFollowsTheProfileTimezone() {
        let at = instant("2026-12-22T16:59:00Z")
        #expect(H.greeting(timeZone: "America/New_York", now: at) == "Morning")
        #expect(H.greeting(timeZone: "America/New_York", now: instant("2026-12-22T17:00:00Z")) == "Afternoon")
        #expect(H.greeting(timeZone: "America/New_York", now: instant("2026-12-22T23:00:00Z")) == "Evening")
        #expect(H.greeting(timeZone: "Europe/London", now: at) == "Afternoon")
        #expect(H.greeting(timeZone: "Nowhere/Town", now: at) == nil)
    }

    @Test func durations() {
        #expect(H.deltaSeconds(18 * 60) == "+18m")
        #expect(H.deltaSeconds(-65 * 60) == "−1h 05m")
        #expect(H.deltaSeconds(10) == "±0m")
        #expect(H.hoursMinutes(26_220) == "7h 17m")
        #expect(H.hoursMinutes(38 * 60) == "38m")
        #expect(H.plannedMinutes(2700) == "45 min")
        #expect(H.plannedMinutes(nil) == nil)
        #expect(H.plannedMinutes(0) == nil)
        let start = instant("2026-12-02T06:30:00Z")
        #expect(H.elapsedSeconds(since: start, now: instant("2026-12-02T07:02:14.900Z")) == 32 * 60 + 14)
        #expect(H.elapsedSeconds(since: start, now: instant("2026-12-02T06:29:00Z")) == 0)
        #expect(H.elapsed(0) == "00:00")
        #expect(H.elapsed(32 * 60 + 14) == "32:14")
        #expect(H.elapsed(3600 + 2 * 60 + 14) == "1:02:14")
        #expect(H.elapsed(-5) == "00:00")
    }

    @Test func workoutText() {
        #expect(H.workoutMetaParts(kind: "strength", sport: nil, plannedDurationS: 3600) == ["Strength", "60 min"])
        #expect(H.workoutMetaParts(kind: "cardio", sport: "run", plannedDurationS: nil) == ["Run"])
        #expect(
            H.workoutMetaParts(kind: "strength", sport: nil, plannedDurationS: 3600, exerciseCount: 6)
                == ["Strength", "60 min", "6 exercises"])
        #expect(
            H.workoutMetaParts(kind: "cardio", sport: "run", plannedDurationS: 2400, plannedDistanceM: 7000)
                == ["Run", "40 min", "7 km"])
        #expect(H.workoutMetaParts(kind: "cardio", sport: "run", plannedDurationS: 2400) == ["Run", "40 min"])
        #expect(H.exerciseNames(["Bench", "Pull-ups"]) == "Bench · Pull-ups")
        #expect(H.exerciseNames(["A", "B", "C", "D"]) == "A · B · C · D")
        #expect(H.exerciseNames(["A", "B", "C", "D", "E", "F"]) == "A · B · C · D · +2")
        #expect(H.exerciseNames(nil) == nil)
        #expect(H.exerciseNames([]) == nil)
        #expect(H.exerciseNames([" "]) == nil)
        #expect(H.todayCount(total: 0, unplanned: 0, underway: 0) == "0 planned")
        #expect(H.todayCount(total: 3, unplanned: 0, underway: 0) == "3 planned")
        #expect(H.todayCount(total: 4, unplanned: 1, underway: 1) == "3 planned · 1 unplanned · 1 underway")
        #expect(H.todayCount(total: 1, unplanned: 1, underway: 1) == "0 planned · 1 unplanned · 1 underway")
        #expect(H.todayCount(total: 2, unplanned: 0, underway: 2) == "2 planned · 2 underway")
        #expect(H.noteMarkLabel(count: 1, top: "info") == "1 coach note")
        #expect(H.noteMarkLabel(count: 2, top: "caution") == "2 coach notes, caution")
        #expect(H.statusLabel("skipped", replaced: true) == "Replaced")
        #expect(H.statusLabel("in_progress") == "In progress")
        #expect(H.statusLabel("new_state") == "new_state")
    }

    @Test func distances() {
        #expect(
            H.distancePair(done: 18_400, planned: 32_000, sport: "run", .km)
                == DistancePair(done: "18.4", planned: "32", unit: "km"))
        #expect(
            H.distancePair(done: 8046.72, planned: 16_093.44, sport: "run", .mi)
                == DistancePair(done: "5", planned: "10", unit: "mi"))
        #expect(
            H.distancePair(done: 1200, planned: 3000, sport: "swim", .mi)
                == DistancePair(done: "1,200", planned: "3,000", unit: "m"))
        #expect(H.planDistance(7000, sport: "run", .km) == "7 km")
        #expect(H.planDistance(1500, sport: "swim", .km) == "1,500 m")
        #expect(H.volumeDistance(12_070, sport: "run", .km) == DistanceValue(value: "12.1", unit: "km"))
        #expect(H.volumeDistance(12_070, sport: "run", .mi) == DistanceValue(value: "7.5", unit: "mi"))
        #expect(H.volumeDistance(40_000, sport: "bike", .mi) == DistanceValue(value: "24.9", unit: "mi"))
        #expect(H.volumeDistance(1500, sport: "swim", .mi) == DistanceValue(value: "1,500", unit: "m"))
        #expect(H.volumeDistance(0, sport: "run", .mi) == DistanceValue(value: "0", unit: "mi"))
        #expect(H.volumeDistance(nil, sport: "run", .mi) == nil)
        // As JavaScript's toFixed(1): a tie goes away from zero, anything else by the exact value.
        #expect(H.fixed1(0.25) == "0.3")
        #expect(H.fixed1(0.75) == "0.8")
        #expect(H.fixed1(1.05) == "1.1")
        #expect(H.fixed1(1.45) == "1.4")
    }

    @Test func gaugeAndBars() {
        #expect(H.gaugeFraction(82) == 0.82)
        #expect(H.gaugeFraction(140) == 1)
        #expect(H.gaugeFraction(-3) == 0)
        #expect(H.gaugeFraction(nil) == nil)
        #expect(H.gaugeFraction(.nan) == nil)
        #expect(H.stripOpacity("warmup") == 0.4)
        #expect(H.stripOpacity("cooldown") == 0.4)
        #expect(H.stripOpacity("work") == 1)
        #expect(H.hours(6) == "6")
        #expect(H.hours(5.46) == "5.5")
        #expect(H.barShare(nil, maxHours: 5) == nil)
        #expect(H.barShare(2.5, maxHours: 5) == 0.5)
        #expect(H.barShare(1, maxHours: 0) == nil)
    }

    @Test func phasesDescription() throws {
        let chart = try decoded(
            HomeGoal.Phases.self,
            from: Data(
                """
                {"groups":[{"key":"a","label":"Base","weeks":[
                {"weekStart":"2026-11-02","hours":2,"state":"past"},
                {"weekStart":"2026-11-09","hours":null,"state":"current"}]}],"maxHours":2}
                """.utf8))
        #expect(H.describePhases(chart) == "Planned hours per week by phase. Base, 2 weeks: 2 h, none planned.")
    }

    @Test func activitySummaries() {
        let ride = ActivityText.reviewSummary(
            sport: "cycling", distanceM: 38_800, durationS: 3730, avgHrBpm: 141, unit: .mi)
        #expect(ride.sport == "Cycling")
        #expect(ride.line == "24.11 mi · 1:02:10 · avg 141 bpm")
        #expect(ride.short == "Cycling 24.11 mi · 1:02:10")
        let swim = ActivityText.reviewSummary(
            sport: "lap_swimming", distanceM: 2000, durationS: 3730, avgHrBpm: 141, unit: .mi)
        #expect(swim.short == "Lap Swimming 2,000 m · 1:02:10")
        let lift = ActivityText.reviewSummary(
            sport: "strength_training", distanceM: 0, durationS: 3000, avgHrBpm: nil, unit: .km)
        #expect(lift.line == "50:00")
        #expect(lift.short == "Strength training 50:00")
        let empty = ActivityText.reviewSummary(sport: nil, distanceM: nil, durationS: nil, avgHrBpm: nil, unit: .km)
        #expect(empty.line == "")
        #expect(empty.short == "Activity")
    }

    @Test func addedWorkoutTitles() {
        let cases: [(String?, String)] = [
            ("strength_training", "Strength"), ("running", "Run"), ("treadmill_running", "Run"),
            ("indoor_cycling", "Bike"), ("cycling", "Bike"), ("lap_swimming", "Swim"),
            ("open_water_swimming", "Swim"), ("hiit", "HIIT"), ("rowing", "Rowing"),
            ("stand_up_paddleboarding", "Stand Up Paddleboarding"), (nil, "Activity"), ("", "Activity"),
        ]
        for (sport, title) in cases {
            #expect(ActivityText.addedWorkoutTitle(sport) == title)
        }
    }

    @Test func sessionClock() {
        func event(_ name: String, _ time: String) -> SessionClockEvent {
            SessionClockEvent(event: name, at: instant("2026-11-02T\(time):00Z"))
        }
        #expect(SessionClock.activeSeconds([]) == 0)
        #expect(
            SessionClock.activeSeconds([
                event("start", "10:00"), event("pause", "10:20"), event("resume", "10:30"), event("finish", "11:00"),
            ]) == 3000)
        #expect(
            SessionClock.activeSeconds([
                event("finish", "12:00"), event("resume", "10:20"), event("pause", "10:10"),
                event("start", "10:00"), event("resume", "11:00"), event("pause", "10:50"),
            ]) == 6000)
        let open = [event("start", "10:00"), event("pause", "10:10"), event("resume", "10:20")]
        #expect(SessionClock.activeSeconds(open) == 600)
        #expect(SessionClock.activeSeconds(open, now: instant("2026-11-02T10:25:00Z")) == 900)
        #expect(
            SessionClock.activeSeconds(
                [event("pause", "09:00"), event("start", "10:00"), event("edit_times", "10:05"), event("finish", "10:30")]
            ) == 1800)
        #expect(
            SessionClock.activeSeconds(
                [event("finish", "10:00"), event("pause", "10:00"), event("resume", "10:00"), event("start", "10:00")])
                == 0)
        #expect(SessionClock.activeSeconds([event("start", "10:00")], now: instant("2026-11-02T09:00:00Z")) == 0)
        #expect(SessionClock.clock(0) == "0:00")
        #expect(SessionClock.clock(75) == "1:15")
        #expect(SessionClock.clock(3600) == "1:00:00")
        #expect(SessionClock.clock(3725) == "1:02:05")
        #expect(SessionClock.clock(-5) == "0:00")
        #expect(
            SessionClock.dockTime(status: "in_progress", events: open, now: instant("2026-11-02T10:25:00Z"))
                == "15:00")
        #expect(
            SessionClock.dockTime(status: "paused", events: open, now: instant("2026-11-02T10:45:00Z")) == "Paused")
    }
}
