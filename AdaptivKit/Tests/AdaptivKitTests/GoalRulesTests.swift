import Foundation
import Testing

@testable import AdaptivKit

// The cases of the PWA's `domain/goals` tests: primary, status, schema and target date.

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }
private let today = day("2026-12-08")

/// Ids by name, so that goals can be told apart.
private let ids = Dictionary(uniqueKeysWithValues: ["now", "next", "later", "Now", "Next", "Open", "s", "p"].map { ($0, UUID()) })

private func goal(
    _ name: String, _ start: String?, _ target: String?, priority: String = "primary", status: String = "active"
) -> PrimaryCandidate {
    PrimaryCandidate(
        id: ids[name]!, name: name, priority: priority, status: status, startDate: start.map(day),
        targetDate: target.map(day))
}

@Suite struct PrimaryRuleTests {
    private let now = goal("now", nil, "2026-12-15")
    private let next = goal("next", "2026-12-16", nil)

    @Test func currentGoalUntilTheNextOneStarts() {
        #expect(PrimaryRules.current([next, now], today: today)?.name == "now")
        #expect(PrimaryRules.current([next, now], today: day("2026-12-15"))?.name == "now")
        #expect(PrimaryRules.current([now, next], today: day("2026-12-16"))?.name == "next")
    }

    @Test func keptPastItsTargetWhileNothingElseStarted() {
        let later = goal("later", "2027-02-01", nil)
        #expect(PrimaryRules.current([now, later], today: day("2027-01-01"))?.name == "now")
    }

    @Test func ignoresSecondaryAndInactive() {
        let others = [goal("s", nil, nil, priority: "secondary"), goal("p", nil, nil, status: "paused")]
        #expect(PrimaryRules.current(others, today: today) == nil)
        #expect(PrimaryRules.current([next], today: today) == nil)
        #expect(PrimaryRules.current([PrimaryCandidate()], today: today) != nil)
    }

    @Test func rolesToday() {
        let all = [now, next]
        #expect(all.map { PrimaryRules.role($0, in: all, today: today) } == [.primary, .nextPrimary])
        #expect(all.map { PrimaryRules.role($0, in: all, today: day("2026-12-16")) } == [.secondary, .primary])
    }

    private let current = goal("Now", nil, "2026-12-15")

    private func add(_ start: String?, _ target: String?, to primaries: [PrimaryCandidate]) -> PrimaryRules.Check {
        PrimaryRules.check(
            id: nil, alreadyPrimary: false, startDate: start.map(day), targetDate: target.map(day),
            primaries: primaries, today: today)
    }

    private func refusal(_ check: PrimaryRules.Check) -> (GoalFormField, String)? {
        if case .refused(let field, let message) = check { return (field, message) }
        return nil
    }

    @Test func laterGoalReplacesNothing() {
        #expect(add("2026-12-16", "2027-03-01", to: [current]) == .allowed(replaces: nil))
    }

    @Test func refusesALaterStartInsideTheRange() {
        let found = refusal(add("2026-12-15", nil, to: [current]))
        #expect(found?.0 == .startDate)
        #expect(found?.1 == "Now is your primary goal until Tue, Dec 15, 2026. Choose a start date after that.")
    }

    @Test func refusesAnyLaterGoalWhileTheCurrentOneIsOpenEnded() {
        let found = refusal(add("2030-01-01", nil, to: [goal("Open", nil, nil)]))
        #expect(found?.0 == .startDate)
        #expect(found?.1 == "Open is primary and has no target date, so it is still ongoing. Give it a target date first.")
    }

    @Test func aGoalThatStartsNowReplaces() {
        #expect(add(nil, nil, to: [current]) == .allowed(replaces: current))
        let open = goal("Open", nil, nil)
        #expect(add("2026-12-08", "2027-01-01", to: [open]) == .allowed(replaces: open))
    }

    @Test func mustEndBeforeTheNextStarts() {
        let upcoming = goal("Next", "2026-12-20", nil)
        let found = refusal(add(nil, nil, to: [current, upcoming]))
        #expect(found?.0 == .targetDate)
        #expect(found?.1 == "Next is your primary goal from Sun, Dec 20, 2026. Choose a target date before then.")
        #expect(add(nil, "2026-12-19", to: [current, upcoming]) == .allowed(replaces: current))
    }

    @Test func editingAPrimaryNeverReplacesAndIgnoresItself() {
        let upcoming = goal("Next", "2026-12-16", nil)
        func edit(_ name: String, _ start: String?, _ target: String?) -> PrimaryRules.Check {
            PrimaryRules.check(
                id: ids[name]!, alreadyPrimary: true, startDate: start.map(day), targetDate: target.map(day),
                primaries: [current, upcoming], today: today)
        }
        #expect(edit("Now", nil, "2026-12-14") == .allowed(replaces: nil))
        #expect(refusal(edit("Now", nil, nil))?.0 == .targetDate)
        #expect(refusal(edit("Next", nil, nil))?.0 == .startDate)
    }
}

@Suite struct GoalStatusRuleTests {
    @Test func transitions() {
        let allowed: Set<String> = [
            "active>paused", "active>completed", "active>archived", "paused>active", "paused>completed",
            "paused>archived", "completed>archived", "completed>active",
        ]
        let all: [GoalStatus] = [.active, .paused, .completed, .archived]
        for from in all {
            for to in all {
                let expected = from == to || allowed.contains("\(from.rawValue)>\(to.rawValue)")
                #expect(GoalStatusRules.canTransition(from, to: to) == expected, "\(from) -> \(to)")
            }
        }
    }

    @Test func progress() {
        let milestones = ["2026-01-01", "2026-06-10", "2026-06-11"].map(day)
        let future = GoalStatusRules.progress(
            targetDate: day("2026-06-22"), milestones: milestones, today: day("2026-06-10"))
        #expect(future.daysToTarget == 12 && future.total == 3 && future.past == 1)
        func days(_ target: String?, _ today: String) -> Int? {
            GoalStatusRules.progress(targetDate: target.map(day), milestones: [], today: day(today)).daysToTarget
        }
        #expect(days("2026-06-10", "2026-06-10") == 0)
        #expect(days("2026-06-07", "2026-06-10") == -3)
        #expect(days(nil, "2026-06-10") == nil)
        #expect(days("2026-03-30", "2026-03-01") == 29)
    }

    @Test func milestonesAfterTheTargetAreNotCounted() {
        #expect(GoalStatusRules.isAfterGoal(day("2027-02-10"), targetDate: day("2027-02-09")))
        #expect(!GoalStatusRules.isAfterGoal(day("2027-02-09"), targetDate: day("2027-02-09")))
        #expect(!GoalStatusRules.isAfterGoal(day("2027-02-08"), targetDate: day("2027-02-09")))
        #expect(!GoalStatusRules.isAfterGoal(day("2099-01-01"), targetDate: nil))
        let milestones = ["2026-06-01", "2026-06-22", "2026-07-01", "2028-05-01"].map(day)
        func count(_ target: String?, _ today: String) -> [Int] {
            let found = GoalStatusRules.progress(
                targetDate: target.map(day), milestones: milestones, today: day(today))
            return [found.total, found.past]
        }
        #expect(count("2026-06-22", "2026-06-30") == [2, 2])
        #expect(count("2026-06-22", "2026-06-10") == [2, 1])
        #expect(count(nil, "2026-06-30") == [4, 2])
    }

    @Test func daysInWords() {
        #expect(GoalStatusRules.describeDaysToTarget(12) == "in 12 days")
        #expect(GoalStatusRules.describeDaysToTarget(1) == "in 1 day")
        #expect(GoalStatusRules.describeDaysToTarget(0) == "today")
        #expect(GoalStatusRules.describeDaysToTarget(-3) == "3 days ago")
        #expect(GoalStatusRules.describeDaysToTarget(nil) == "No target date")
    }
}

@Suite struct GoalTextTests {
    @Test func durations() {
        let good = [("1:30:00", 5400), ("0:45:30", 2730), ("45:30", 2730), ("90:00", 5400), (" 3:05:09 ", 11109)]
        for (text, seconds) in good { #expect(GoalText.parseDuration(text) == seconds, "\(text)") }
        for text in ["1:75:00", "1:30:75", "45:75", "abc", "", "1:2:3:4", "-1:00", "1.5:00", "45"] {
            #expect(GoalText.parseDuration(text) == nil, "\(text)")
        }
        #expect(GoalText.formatDuration(5400) == "1:30:00")
        #expect(GoalText.formatDuration(59) == "0:00:59")
        #expect(GoalText.parseDuration(GoalText.formatDuration(12345)) == 12345)
    }

    private func lines(_ json: String, _ weight: WeightUnit = .kg, _ distance: DistanceUnit = .km) throws -> [String] {
        let metrics = try decoded(GoalViewData.TargetMetrics.self, from: Data(json.utf8))
        return GoalText.metricLines(metrics, weight: weight, distance: distance)
    }

    @Test func metricLines() throws {
        #expect(
            try lines(#"{"distance":"10k","target_finish_time_s":2400}"#)
                == ["Distance: 10k", "Target finish time: 0:40:00"])
        #expect(
            try lines(#"{"lifts":[{"exercise_name":"Squat","weight_kg":140,"reps":5}]}"#) == ["Squat: 140 kg × 5"])
        #expect(try lines("{}") == [])
        #expect(try lines(#"{"distance_km":99.779}"#, .kg, .mi) == ["Distance: 62 mi"])
        #expect(try lines(#"{"distance_km":99.779}"#) == ["Distance: 99.779 km"])
        #expect(try lines(#"{"distance_km":160}"#) == ["Distance: 160 km"])
        #expect(try lines(#"{"target_finish_time_s":60}"#, .kg, .mi) == ["Target finish time: 0:01:00"])
        let lifts = #"{"lifts":[{"exercise_name":"Squat","weight_kg":102.06,"reps":5}]}"#
        #expect(try lines(lifts, .lb) == ["Squat: 225 lb × 5"])
        #expect(try lines(lifts) == ["Squat: 102.1 kg × 5"])
    }
}
