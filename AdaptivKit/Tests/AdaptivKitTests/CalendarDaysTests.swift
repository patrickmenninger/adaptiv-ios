import Foundation
import Testing

@testable import AdaptivKit

private func d(_ text: String) -> CalendarDate { CalendarDate(text)! }
/// A stable id for a name of the web app's tests.
private func id(_ name: String) -> UUID {
    let hex = name.utf8.map { String(format: "%02x", $0) }.joined()
    return UUID(uuidString: "00000000-0000-4000-8000-\(String(repeating: "0", count: max(0, 12 - hex.count)))\(hex.suffix(12))")!
}

private let today = d("2026-12-03")

private func plan(
    _ name: String, _ date: String, _ status: String = "planned", kind: String = "cardio", sport: String? = "run",
    time: String? = nil, durationS: Int? = nil, adhoc: Bool = false, replaced: Bool = false, session: String? = nil
) -> CalendarEntry {
    .planned(
        .init(
            date: d(date), id: id(name), title: name, kind: ServerValue(kind), sport: sport.map { ServerValue($0) },
            status: ServerValue(status), rescheduled: false, time: time, durationS: durationS, adhoc: adhoc,
            replaced: replaced, sessionId: session.map(id)))
}

private func info(
    _ durationS: Double?, distanceM: Double? = nil, avgHrBpm: Double? = nil, sport: String? = nil,
    garmin: Bool = false
) -> CalendarDone {
    CalendarDone(durationS: durationS, distanceM: distanceM, avgHrBpm: avgHrBpm, sport: sport, garmin: garmin)
}

private func effort(_ date: String, _ kind: String, _ level: Int? = nil) -> CalendarInsights.Effort.Day {
    .init(
        date: d(date), kind: ServerValue(kind), score: level == nil ? nil : 50, level: level,
        doneCount: kind == "rest" ? 0 : 1, tiers: .init(power: 0, hrReserve: 0, rpe: 0, none: 0))
}

private func cell(
    _ date: String, _ entries: [CalendarEntry], _ day: CalendarInsights.Effort.Day? = nil,
    done: [UUID: CalendarDone] = [:]
) -> MonthCell {
    CalendarDays.monthCell(date: d(date), today: today, entries: entries, effort: day, done: done)
}

private func summary(_ date: String, _ entries: [CalendarEntry], _ done: [UUID: CalendarDone] = [:]) -> String {
    CalendarDays.summarizeDay(date: d(date), today: today, entries: entries, done: done).line
}

/// Cases of `domain/calendar/day-sheet.test.ts`.
@Suite struct CalendarDaySheetTests {
    @Test func scoredDayIsShadedAndUnscoredDayIsNot() {
        let entries = [plan("a", "2026-12-01", "completed")]
        let scored = cell("2026-12-01", entries, effort("2026-12-01", "scored", 3))
        #expect(scored.fill == .level(.hard))
        #expect(!scored.missed && !scored.planned)
        let unscored = cell("2026-12-01", entries, effort("2026-12-01", "unscored"))
        #expect(unscored.fill == .done)
        #expect(unscored.level == nil)
    }

    @Test func missedPlannedAndRest() {
        let missed = cell("2026-12-02", [plan("p", "2026-12-02")], effort("2026-12-02", "rest"))
        #expect(missed.fill == .empty && missed.missed && !missed.planned)
        let ahead = cell("2026-12-05", [plan("p", "2026-12-05")], effort("2026-12-05", "rest"))
        #expect(!ahead.missed && ahead.planned)
        let rest = cell("2026-12-04", [], effort("2026-12-04", "rest"))
        #expect(rest.fill == .empty && !rest.missed && !rest.planned && rest.dots.isEmpty)
    }

    @Test func linkedActivityCountsAndReplacedOrAdHocAreNotMissed() {
        let done = [id("p"): info(600, garmin: true)]
        let linked = cell("2026-12-02", [plan("p", "2026-12-02")], done: done)
        #expect(linked.fill == .done && !linked.missed)
        let other = cell(
            "2026-12-02",
            [plan("r", "2026-12-02", "skipped", replaced: true), plan("h", "2026-12-02", adhoc: true)])
        #expect(!other.missed)
        // The replaced plan has no dot.
        #expect(other.dots == ["run"])
    }

    @Test func noEffortMeansNoShadeAndThreeDotsAtMost() {
        let state = cell("2026-12-01", ["a", "b", "c", "d"].map { plan($0, "2026-12-01", "completed") })
        #expect(state.fill == .done)
        #expect(state.dots.count == 3)
    }

    @Test func today_() {
        #expect(cell("2026-12-03", []).isToday)
    }

    @Test func labelsSayNothingLoggedOnlyWithoutEffortData() {
        func label(_ day: CalendarInsights.Effort.Day?) -> String {
            CalendarDays.cellLabel(
                date: d("2026-12-04"), today: today, cell: cell("2026-12-04", [], day), effort: day, review: 0)
        }
        #expect(label(nil) == "Friday, December 4, 2026, nothing logged")
        #expect(label(effort("2026-12-04", "rest")) == "Friday, December 4, 2026")
    }

    @Test func goalAndMilestoneSetTheFlag() {
        let goal = CalendarEntry.goalTarget(.init(date: today, goalId: id("g"), name: "Race"))
        #expect(cell("2026-12-03", [goal]).hasGoal)
        #expect(cell("2026-12-03", [goal]).dots.isEmpty)
    }

    @Test func summaryWithTheTotalOnlyWhenEveryDurationIsKnown() {
        let entries = [plan("a", "2026-12-01", "completed"), plan("b", "2026-12-01", "completed")]
        #expect(summary("2026-12-01", entries, [id("a"): info(3000), id("b"): info(1140)]) == "2 of 2 done · 1 h 09 total")
        #expect(summary("2026-12-01", entries, [id("a"): info(3000), id("b"): info(nil)]) == "2 of 2 done")
    }

    @Test func summaryOfPlannedEmptyAndReplacedDays() {
        #expect(summary("2026-12-05", [plan("a", "2026-12-05")]) == "1 planned")
        #expect(summary("2026-12-05", []) == "Nothing planned")
        #expect(summary("2026-12-01", []) == "Rest day")
        #expect(
            summary(
                "2026-12-01",
                [plan("a", "2026-12-01", "skipped", replaced: true), plan("b", "2026-12-01", "completed")],
                [id("b"): info(60)]) == "1 of 1 done · 1 min total")
    }

    @Test func titlesAndTimes() {
        #expect(CalendarText.dayTitle(today) == "Thursday 3 Dec")
        #expect(CalendarText.dayTitle(d("2026-09-03")) == "Thursday 3 Sept")
        #expect(CalendarText.monthTitle(d("2026-12-15")) == "December 2026")
        #expect(CalendarText.totalTime(4140) == "1 h 09")
        #expect(CalendarText.totalTime(900) == "15 min")
        #expect(CalendarText.longDate(today) == "Thursday, December 3, 2026")
    }

    @Test func nightData() {
        let nothing: CalendarNight? = nil
        let empty = CalendarNight(sleepS: nil, sleepScore: nil, hrvMs: nil, bodyBattery: nil)
        let partial = CalendarNight(sleepS: nil, sleepScore: 70, hrvMs: nil, bodyBattery: nil)
        #expect(CalendarDays.nightHasData(nothing) == false)
        #expect(CalendarDays.nightHasData(empty) == false)
        #expect(CalendarDays.nightHasData(partial) == true)
    }

    @Test func gridKinds() {
        #expect(CalendarDays.gridCellKind(date: d("2026-12-05"), today: today, state: .known(.rest)) == .future)
        #expect(CalendarDays.gridCellKind(date: d("2026-12-01"), today: today, state: .known(.rest)) == .rest)
        #expect(CalendarDays.gridCellKind(date: d("2026-12-05"), today: today, state: .known(.planned)) == .planned)
        #expect(CalendarDays.gridCellKind(date: d("2026-12-01"), today: today, state: .unknown("x")) == .future)
    }

    /// A strength and a linked cardio session on one day (17 Nov regression).
    @Test func strengthAndLinkedRunOnOneDay() {
        let run = info(3206, distanceM: 9283, avgHrBpm: 140, sport: "running", garmin: true)
        let lift = info(4088)
        let done = [id("p-run"): run, id("p-str"): lift]
        let entries = [
            plan("p-str", "2026-11-17", "completed", kind: "strength", sport: nil, session: "s-str"),
            plan("p-run", "2026-11-17", "completed", session: "s-run"),
        ]
        #expect(CalendarDays.doneRowMeta(run, sport: "run", unit: .km) == "9.3 km · 53:26 · avg HR 140 · Garmin")
        #expect(CalendarDays.doneRowMeta(lift, sport: nil, unit: .km) == "68 min · logged in app")
        #expect(CalendarDays.doneRowMeta(nil, sport: nil, unit: .km) == "Logged in app")
        #expect(summary("2026-11-17", entries, done) == "2 of 2 done · 2 h 02 total")
    }

    @Test func doneInfoByOwnIdElseThroughTheSession() {
        let workout = plan("p", "2026-12-01", "planned", session: "s").workout!
        #expect(CalendarDays.doneInfo(workout, [id("s"): info(1)]) == info(1))
        #expect(CalendarDays.doneInfo(workout, [id("p"): info(2), id("s"): info(1)]) == info(2))
        #expect(CalendarDays.isDone(workout, [id("s"): info(1)]))
        #expect(!CalendarDays.isDone(workout, [:]))
    }

    @Test func rowMetaAndStatus() {
        let done: [UUID: CalendarDone] = [:]
        func meta(_ entry: CalendarEntry) -> String {
            CalendarDays.rowMeta(entry.workout!, info: nil, isDone: false, unit: .km)
        }
        #expect(meta(plan("a", "2026-12-05", time: "06:30:00", durationS: 3600)) == "6:30 AM · 60 min")
        #expect(meta(plan("a", "2026-12-05")) == "Run")
        #expect(meta(plan("a", "2026-12-05", sport: nil)) == "Cardio")
        #expect(meta(plan("a", "2026-12-05", kind: "strength", sport: nil)) == "Strength")

        func status(_ entry: CalendarEntry) -> CalendarRowStatus {
            CalendarDays.rowStatus(entry.workout!, date: entry.date!, today: today, done: done)
        }
        #expect(status(plan("a", "2026-12-01", "completed")) == .done)
        #expect(status(plan("a", "2026-12-01")) == .missed)
        #expect(status(plan("a", "2026-12-01", "skipped")) == .skipped)
        #expect(status(plan("a", "2026-12-01", "skipped", replaced: true)) == .other("Replaced"))
        #expect(status(plan("a", "2026-12-03", "in_progress")) == .live)
        #expect(status(plan("a", "2026-12-05")) == .other("Planned"))
        #expect(CalendarRowStatus.live.text == "LIVE")
    }

    @Test func targetsAndTitles() {
        #expect(CalendarDays.target(plan("p", "2026-12-01")) == .workout(id("p")))
        #expect(CalendarDays.target(plan("p", "2026-12-01", session: "s")) == .session(id("s")))
        let session = CalendarEntry.session(
            .init(date: today, id: id("s"), kind: .known(.cardio), status: .known(.completed)))
        #expect(CalendarDays.target(session) == .session(id("s")))
        #expect(CalendarDays.title(session) == "Unplanned cardio session")
        #expect(session.workout?.type == "other")
        let goal = CalendarEntry.goalTarget(.init(date: today, goalId: id("g"), name: "Race"))
        #expect(CalendarDays.target(goal) == .goal(id("g")))
        #expect(CalendarDays.target(.unrecognized(type: "x", date: today)) == nil)
    }
}

/// Cases of `domain/calendar/week.test.ts`, and `entriesByDate` / `isDayLoaded` of `view.test.ts`.
@Suite struct CalendarWeekTests {
    private func totals(_ entries: [CalendarEntry], _ done: [UUID: CalendarDone] = [:]) -> WeekTotals {
        CalendarDays.weekTotals(entries, done: done)
    }

    private func week(_ name: String, _ status: String = "planned", durationS: Int? = 3600, replaced: Bool = false)
        -> CalendarEntry
    {
        plan(name, "2026-12-07", status, durationS: durationS, replaced: replaced)
    }

    @Test func sumsDoneAndPlanned() {
        #expect(
            totals([week("a", "completed"), week("b")], [id("a"): info(1800, garmin: true)])
                == WeekTotals(doneS: 1800, plannedS: 7200))
    }

    @Test func unknownsAreLeftOut() {
        #expect(totals([week("a"), week("b")], [id("a"): info(1800), id("b"): info(nil)]).doneS == nil)
        #expect(totals([week("a", durationS: nil)]) == WeekTotals(doneS: nil, plannedS: nil))
        #expect(
            totals([week("a", "skipped"), week("b", replaced: true), week("c", durationS: 600)]).plannedS == 600)
        let goal = CalendarEntry.goalTarget(.init(date: d("2026-12-07"), goalId: id("g"), name: "x"))
        #expect(totals([goal]) == WeekTotals(doneS: nil, plannedS: nil))
    }

    @Test func words() {
        #expect(CalendarText.weekTotals(.init(doneS: 8520, plannedS: 27_600)) == "2 h 22 done · 7 h 40 planned")
        #expect(CalendarText.weekTotals(.init(doneS: nil, plannedS: 2700)) == "45 min planned")
        #expect(CalendarText.weekTotals(.init(doneS: nil, plannedS: nil)) == "")
        #expect(CalendarText.weekRange(d("2026-12-07"), d("2026-12-13")) == "7 – 13 December")
        #expect(CalendarText.weekRange(d("2026-11-30"), d("2026-12-06")) == "30 Nov – 6 Dec")
    }

    @Test func entriesByDateAndLoadedDays() {
        let goals = ["g", "h"].map {
            CalendarEntry.goalTarget(.init(date: d("2026-10-20"), goalId: id($0), name: $0))
        }
        let byDate = CalendarDays.entriesByDate(goals)
        #expect(byDate[d("2026-10-20")]?.count == 2)
        #expect(byDate[d("2026-10-21")] == nil)
        let from = d("2026-10-19")
        let to = d("2026-10-25")
        #expect(CalendarDays.isDayLoaded(from, from: from, to: to))
        #expect(!CalendarDays.isDayLoaded(d("2026-10-26"), from: from, to: to))
        #expect(!CalendarDays.isDayLoaded(nil, d("2026-10-20")))
    }
}
