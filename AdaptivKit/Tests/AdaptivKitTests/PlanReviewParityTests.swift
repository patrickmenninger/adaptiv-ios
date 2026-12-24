import Foundation
import Testing

@testable import AdaptivKit

/// The review of a plan against what the web app's own code gives (`plan-review-expected.json`).
struct PlanReviewParityTests {
    struct Expected: Decodable {
        struct Row: Decodable, Equatable {
            let name: String
            let movement: String?
            let round: String?
            let targets: String?
            let notes: String?
            let amount: String
        }
        struct Exercise: Decodable, Equatable {
            let name: String
            let rest: String?
            let sets: [String]
        }
        struct Workout: Decodable {
            let index: Int
            let title: String
            let date: String
            let meta: String
            let exercises: [Exercise]?
            let rows: [Row]?
        }
        struct Week: Decodable {
            let start: CalendarDate
            let title: String
            let count: String
            let workouts: [Workout]
        }
        struct Staleness: Decodable {
            let firstWorkoutDate: CalendarDate
            let firstWorkoutPast: Bool
            let pastPhaseCount: Int
        }
        struct Choice: Decodable {
            struct Body: Decodable {
                struct Milestone: Decodable {
                    let index: Int
                    let keep: Bool
                    let date: CalendarDate?
                }
                struct Conflict: Decodable {
                    let planned_workout_id: UUID
                    let action: String
                }
                let milestones: [Milestone]
                let conflicts: [Conflict]
            }
            let removed: [Int]
            let dates: [String: CalendarDate]
            let replaced: [UUID]
            let body: Body
            let problem: String?
        }
        struct Recorded: Decodable {
            let weeks: [String: [Week]]
            let phaseDays: [Int]
            let staleness: Staleness?
            let decisions: [Choice]
        }
        struct Made: Decodable {
            let plan: StoredPlan
            let exercises: [PlanExercise]
            let units: Units
            let weeks: [String: [Week]]
        }
        let recorded: [String: Recorded]
        let made: Made
    }

    private func expected() throws -> Expected {
        try decodeFixture(Expected.self, "plan-review-expected")
    }

    private func compare(_ weeks: [PlanWeek], _ expected: [Expected.Week]) {
        #expect(weeks.map(\.id) == expected.map(\.start))
        #expect(weeks.map(\.title) == expected.map(\.title))
        #expect(weeks.map(\.countText) == expected.map(\.count))
        for (week, other) in zip(weeks, expected) {
            #expect(week.workouts.map(\.id) == other.workouts.map(\.index))
            #expect(week.workouts.map(\.title) == other.workouts.map(\.title))
            #expect(week.workouts.map(\.date) == other.workouts.map(\.date))
            #expect(week.workouts.map(\.meta) == other.workouts.map(\.meta))
            for (workout, web) in zip(week.workouts, other.workouts) {
                switch workout.content {
                case .strength(let exercises):
                    let mine = exercises.map { Expected.Exercise(name: $0.name, rest: $0.rest, sets: $0.sets) }
                    #expect(mine == web.exercises)
                case .cardio(let rows):
                    let mine = rows.map {
                        Expected.Row(
                            name: $0.name, movement: $0.movement, round: $0.round, targets: $0.targets,
                            notes: $0.notes, amount: $0.amount)
                    }
                    #expect(mine == web.rows)
                }
            }
        }
    }

    @Test(arguments: ["plan-review", "plan-review-stale"])
    func recordedPlan(name: String) throws {
        let view = try decodeFixture(PlanReviewViewData.self, name)
        let plan = try #require(view.plan)
        let web = try #require(try expected().recorded[name])
        for start in [WeekStart.sunday, .monday] {
            let weeks = PlanWeek.weeks(
                plan.workouts, exercises: view.exercises, units: view.units, weekStart: start, phases: plan.phases)
            compare(weeks, try #require(web.weeks[String(start.rawValue)]))
        }
        #expect(PlanReviewPage(view).phases.map(\.days) == web.phaseDays)
        // The server's answer is what the web app's staleness rule gives.
        #expect(view.stale?.firstWorkoutDate == web.staleness?.firstWorkoutDate)
        #expect(view.stale?.firstWorkoutPast == web.staleness?.firstWorkoutPast)
        #expect(view.stale?.pastPhaseCount == web.staleness?.pastPhaseCount)
    }

    @Test func madeUpPlan() throws {
        let made = try expected().made
        for start in [WeekStart.sunday, .monday] {
            let weeks = PlanWeek.weeks(
                made.plan.workouts, exercises: made.exercises, units: made.units, weekStart: start,
                phases: made.plan.phases)
            compare(weeks, try #require(made.weeks[String(start.rawValue)]))
        }
    }

    @Test func decisionBodiesAndTheirProblems() throws {
        let view = try decodeFixture(PlanReviewViewData.self, "plan-review")
        let cases = try #require(try expected().recorded["plan-review"]).decisions
        #expect(cases.count == 5)
        for web in cases {
            var choices = PlanReviewChoices()
            choices.removed = Set(web.removed)
            choices.dates = Dictionary(
                uniqueKeysWithValues: web.dates.compactMap { key, date in Int(key).map { ($0, date) } })
            choices.replaced = Set(web.replaced)
            let body = choices.decisions(for: view)
            #expect(body.milestones.map(\.index) == web.body.milestones.map(\.index))
            #expect(body.milestones.map(\.keep) == web.body.milestones.map(\.keep))
            #expect(body.milestones.map(\.date) == web.body.milestones.map(\.date))
            #expect(body.conflicts.map(\.plannedWorkoutId) == web.body.conflicts.map(\.planned_workout_id))
            #expect(body.conflicts.map(\.action.rawValue) == web.body.conflicts.map(\.action))
            #expect(choices.problem(for: view) == web.problem)
        }
    }
}
