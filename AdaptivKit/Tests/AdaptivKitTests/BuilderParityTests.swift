import Foundation
import Testing

@testable import AdaptivKit

// The strength builder and the picker against `Fixtures/builder-expected.json`, which is the output of
// the web app's own modules (`builder.ts`, `plan-issues.ts`, `schema.ts`, `picker.ts`).

private func expected(_ key: String) throws -> [[String: Any]] {
    let object = try JSONSerialization.jsonObject(with: fixture("builder-expected")) as? [String: Any]
    return try #require(object?[key] as? [[String: Any]])
}

private func json(_ value: some Encodable) throws -> NSDictionary {
    try #require(
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
}

private func planning() throws -> PlanningViewData {
    try decodeFixture(PlanningViewData.self, "planning")
}

private func names() throws -> [UUID: String] {
    Dictionary(try planning().exercises.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
}

/// The web app's form state as this app's draft.
private func draft(_ state: [String: Any]) throws -> StrengthDraft {
    func text(_ object: [String: Any], _ key: String) -> String { object[key] as? String ?? "" }
    let date = try #require(CalendarDate(text(state, "scheduled_date")))
    let exercises = try (state["exercises"] as? [[String: Any]] ?? []).map { exercise in
        DraftExercise(
            exerciseId: try #require(UUID(uuidString: text(exercise, "exercise_id"))),
            restS: text(exercise, "rest_s"), instructions: text(exercise, "instructions"),
            sets: (exercise["sets"] as? [[String: Any]] ?? []).map { set in
                DraftSet(
                    targetReps: text(set, "target_reps"), targetRepsMax: text(set, "target_reps_max"),
                    targetWeight: text(set, "target_weight"), targetRpe: text(set, "target_rpe"))
            })
    }
    return StrengthDraft(
        details: PlanDetails(
            title: text(state, "title"), date: date, time: text(state, "scheduled_time"),
            goalId: UUID(uuidString: text(state, "goal_id")), phaseId: UUID(uuidString: text(state, "phase_id")),
            durationMinutes: text(state, "planned_duration_min"), instructions: text(state, "instructions")),
        exercises: exercises)
}

struct BuilderParityTests {
    @Test func payloadsAndProblemsMatchTheWebApp() throws {
        let cases = try expected("builder")
        #expect(cases.count > 15)
        for item in cases {
            let name = item["name"] as? String ?? "?"
            let unit = try #require(WeightUnit(rawValue: item["unit"] as? String ?? ""))
            let value = try draft(try #require(item["state"] as? [String: Any]))
            let lines = item["lines"] as? [String] ?? []
            do {
                let workout = try value.workout(unit: unit, names: try names())
                #expect(lines.isEmpty, "\(name): expected \(lines)")
                let payload = try #require(item["payload"] as? NSDictionary, "\(name)")
                #expect(try json(workout) == payload, "\(name)")
            } catch let problems as PlanProblems {
                #expect(problems.lines == lines, "\(name)")
            }
        }
    }

    @Test func aStoredWorkoutLoadsAsInTheWebApp() throws {
        let plan = try decodeFixture(WorkoutViewData.self, "workout-strength").workout
        for item in try expected("loaded") {
            let unit = try #require(WeightUnit(rawValue: item["unit"] as? String ?? ""))
            let value = StrengthDraft(plan, unit: unit)
            #expect(value.exercises.map { $0.sets.map(\.targetWeight) } == item["weights"] as? [[String]])
            #expect(value.details.durationMinutes == item["duration"] as? String)
            let workout = try value.workout(unit: unit, names: [:])
            #expect(try json(workout) == item["payload"] as? NSDictionary, "\(unit)")
        }
    }

    @Test func searchesMatchTheWebApp() throws {
        let items = ExercisePickerList.merge(
            library: try planning().exercises,
            catalog: try decodeFixture(CatalogViewData.self, "catalog").items)
        for item in try expected("searches") {
            let query = item["query"] as? String ?? ""
            let category = (item["category"] as? String).flatMap(ExerciseCategory.init(rawValue:))
            let result = ExercisePickerList.filter(items, query: query, category: category)
            #expect(result.total == item["total"] as? Int, "\(query)")
            #expect(result.items.map(\.id) == item["keys"] as? [String], "\(query)")
        }
    }

    @Test func daysAreSpokenAsInTheWebApp() throws {
        for item in try expected("dates") {
            let date = try #require(CalendarDate(item["date"] as? String ?? ""))
            #expect(DaySelection.fullDate(date) == item["full"] as? String)
            #expect(DaySelection.dayLabel(date, today: true) == item["today"] as? String)
        }
    }
}
