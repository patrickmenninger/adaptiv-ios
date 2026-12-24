import Foundation
import Testing

@testable import AdaptivKit

// The cardio builder against `Fixtures/cardio-expected.json`, which is the output of the web app's own
// modules (`cardio-builder.ts`, `cardio-step-summary.ts`, `step-preview.ts`, `plan-issues.ts`,
// `schema.ts`).

private func expected(_ key: String) throws -> [[String: Any]] {
    let object = try JSONSerialization.jsonObject(with: fixture("cardio-expected")) as? [String: Any]
    return try #require(object?[key] as? [[String: Any]])
}

private func units(_ name: Any?) -> Units {
    name as? String == "mi"
        ? Units(weight: .lb, distance: .mi, pace: .mi) : Units(weight: .kg, distance: .km, pace: .km)
}

private func text(_ object: [String: Any], _ key: String) -> String { object[key] as? String ?? "" }

/// The web app's form state of a step as this app's draft.
private func step(_ state: [String: Any]) -> DraftStep {
    DraftStep(
        stepType: ServerValue(text(state, "step_type")), repeatCount: text(state, "repeat_count"),
        duration: text(state, "duration"), distance: text(state, "distance"), notes: text(state, "notes"),
        exerciseId: UUID(uuidString: text(state, "exercise_id")),
        targets: (state["targets"] as? [[String: Any]] ?? []).map {
            DraftTarget(metric: ServerValue(text($0, "metric")), low: text($0, "low"), high: text($0, "high"))
        },
        children: (state["children"] as? [[String: Any]] ?? []).map(step))
}

private func json(_ value: some Encodable) throws -> NSDictionary {
    try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
}

struct CardioParityTests {
    @Test func aSwimsPaceIsPer100Metres() throws {
        let step = DraftStep(
            distance: "100", targets: [DraftTarget(metric: .known(.paceSPerKm), low: "1:40", high: "1:45")])
        let draft = CardioDraft(details: PlanDetails(title: "Swim", date: .epoch), sport: .swim, steps: [step])
        let workout = try draft.workout(units: Units(weight: .kg, distance: .mi, pace: .mi), names: [:]).workout
        guard case .cardio(_, let steps) = workout.content else { return #expect(Bool(false)) }
        #expect(steps[0].targets == [CardioTarget(metric: .known(.paceSPerKm), low: 1000, high: 1050)])
        // And back again.
        let shown = CardioDraft(
            template: workout, units: Units(weight: .kg, distance: .km, pace: .km), date: .epoch)?.steps[0].targets[0]
        #expect(shown?.low == "1:40" && shown?.high == "1:45")
    }

    @Test func payloadsAndProblemsMatchTheWebApp() throws {
        let cases = try expected("builder")
        #expect(cases.count > 20)
        for item in cases {
            let name = item["name"] as? String ?? "?"
            let state = try #require(item["state"] as? [String: Any])
            // The web app types a swim's pace per km or mile; here it is per 100 m (A8).
            if name == "a swim in miles" { continue }
            let value = CardioDraft(
                details: PlanDetails(
                    title: text(state, "title"), date: try #require(CalendarDate(text(state, "scheduled_date"))),
                    time: text(state, "scheduled_time"), goalId: UUID(uuidString: text(state, "goal_id")),
                    durationMinutes: text(state, "planned_duration_min"), instructions: text(state, "instructions")),
                sport: try #require(Sport(rawValue: text(state, "sport"))),
                steps: (state["steps"] as? [[String: Any]] ?? []).map(step))
            let lines = item["lines"] as? [String] ?? []
            do {
                let workout = try value.workout(units: units(item["units"]), names: [:])
                #expect(lines.isEmpty, "\(name): expected \(lines)")
                let payload = try #require(item["payload"] as? NSDictionary, "\(name)")
                #expect(try json(workout) == payload, "\(name)")
            } catch let problems as PlanProblems {
                #expect(problems.lines == lines, "\(name)")
            }
        }
    }

    private func check(_ steps: [DraftStep], _ expected: [[String: Any]]) {
        #expect(steps.count == expected.count)
        for (step, item) in zip(steps, expected) {
            #expect(step.duration == text(item, "duration"))
            #expect(step.distance == text(item, "distance"))
            #expect(step.repeatCount == text(item, "repeat"))
            #expect(step.targets.map { [$0.metric.rawValue, $0.low, $0.high] } == item["targets"] as? [[String]])
            check(step.children, item["children"] as? [[String: Any]] ?? [])
        }
    }

    @Test func aStoredWorkoutShowsAsInTheWebApp() throws {
        let plan = try decodeFixture(WorkoutViewData.self, "workout-cardio").workout
        for item in try expected("loaded") {
            let chosen = units(item["units"])
            let value = CardioDraft(plan, units: chosen)
            #expect(value.details.durationMinutes == item["duration"] as? String)
            check(value.steps, item["steps"] as? [[String: Any]] ?? [])
            // In km nothing is rounded, so the web app sends the same. In miles it rounds stored
            // distances and paces; this app sends them as stored, which is what it sends in km.
            let sent = try json(try value.workout(units: chosen, names: [:]))
            let kmPayload = try expected("loaded")[0]["payload"] as? NSDictionary
            #expect(sent == kmPayload, "\(item["units"] as? String ?? "?")")
        }
    }

    @Test func previewsAndCardsMatchTheWebApp() throws {
        for item in try expected("previews") {
            let name = item["name"] as? String ?? "?"
            let chosen = units(item["units"])
            let sport = try #require(Sport(rawValue: item["sport"] as? String ?? ""))
            let steps = (item["steps"] as? [[String: Any]] ?? []).map(step)
            let value = CardioDraft(
                details: PlanDetails(title: "T", date: CalendarDate("2026-12-23")!), sport: sport, steps: steps)
            let preview = value.previewSteps(units: chosen)
            let totals = CardioDraft.previewTotals(preview)
            let wanted = try #require(item["totals"] as? [String: Any])
            #expect(totals.distanceM == wanted["distanceM"] as? Double, "\(name)")
            #expect(totals.seconds == wanted["seconds"] as? Double, "\(name)")
            #expect(totals.estimated == wanted["estimated"] as? Bool, "\(name)")
            #expect(
                CardioDraft.previewSummary(totals, sport: sport, unit: chosen.distance) == item["summary"] as? String,
                "\(name)")
            let widths = preview.isEmpty ? [] : StructureChart.layout(preview).bars.map(\.width)
            let wantedWidths = item["widths"] as? [Double] ?? []
            #expect(widths.count == wantedWidths.count, "\(name)")
            #expect(zip(widths, wantedWidths).allSatisfy { abs($0 - $1) < 0.01 }, "\(name)")
            for (draftStep, card) in zip(steps, item["cards"] as? [[String: Any]] ?? []) {
                let summary = value.summary(of: draftStep, units: chosen)
                #expect(summary.title == card["title"] as? String, "\(name)")
                #expect(summary.amount == card["amount"] as? String, "\(name)")
                #expect(summary.target == (card["target"] as? [String: Any])?["text"] as? String, "\(name)")
            }
        }
    }

    @Test func typedDigitsMatchTheWebApp() throws {
        for item in try expected("digits") {
            let input = item["input"] as? String ?? "?"
            #expect(DurationTyping.text(input) == item["text"] as? String, "\(input)")
        }
    }
}
