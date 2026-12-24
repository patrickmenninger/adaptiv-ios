import Foundation

@testable import AdaptivKit

// Builders for the ported logging tests of the web app (`src/domain/sessions/*.test.ts`).

/// `00000000-0000-4000-8000-…n`, the web tests' `u(n)`.
func u(_ n: Int) -> UUID {
    let digits = String(n)
    let text = "00000000-0000-4000-8000-" + String(repeating: "0", count: 12 - digits.count) + digits
    return UUID(uuidString: text) ?? UUID()
}

func moment(_ text: String) -> Date { Instant(text)?.date ?? .distantPast }

func logRow(
    _ key: Int, logged: Bool = false, planned: Int? = nil, reps: String = "", weight: String = "", rpe: String = ""
) -> LogRow {
    LogRow(
        key: u(key), setId: logged ? u(key + 500_000) : nil, plannedSetId: planned.map(u), reps: reps, weight: weight,
        rpe: rpe, loggedAt: logged ? Instant("2026-11-03T10:10:00Z") : nil)
}

func logBlock(
    _ id: Int, _ rows: [LogRow] = [], superset: Int? = nil, exercise: Int = 900, planned: Int? = nil,
    rest: Int? = nil, position: Int = 0, notes: String = ""
) -> LogBlock {
    LogBlock(
        id: u(id), position: position, exerciseId: u(exercise), plannedExerciseId: planned.map(u), restS: rest,
        supersetId: superset.map(u), notes: notes, rows: rows)
}

/// The blocks with positions 0..n-1.
func positioned(_ blocks: LogBlock...) -> [LogBlock] {
    blocks.enumerated().map { index, block in
        var block = block
        block.position = index
        return block
    }
}

func serverBlock(_ id: Int, exercise: Int, planned: Int?, position: Int, superset: Int? = nil, notes: String? = nil)
    -> SessionBlock
{
    decodedJSON([
        "id": u(id).wire, "exercise_id": u(exercise).wire, "planned_exercise_id": planned.map { u($0).wire } as Any,
        "position": position, "superset_id": superset.map { u($0).wire } as Any, "notes": notes as Any,
    ])
}

func planBlock(_ planned: Int, exercise: Int, rest: Int?, sets: [(id: Int, reps: Int?, kg: Double?, rpe: Double?)])
    -> LivePlanBlock
{
    decodedJSON([
        "planned_exercise_id": u(planned).wire, "exercise_id": u(exercise).wire, "rest_s": rest as Any,
        "sets": sets.map {
            ["planned_set_id": u($0.id).wire, "reps": $0.reps as Any, "weight_kg": $0.kg as Any, "rpe": $0.rpe as Any]
        },
    ])
}

func loggedSet(
    _ id: Int, block: Int = 10, exercise: Int = 100, planned: Int? = nil, position: Int = 0, reps: Int = 5,
    kg: Double? = 100, at: String = "2026-11-03T10:20:00Z"
) -> LoggedSet {
    decodedJSON([
        "id": u(id).wire, "session_exercise_id": u(block).wire, "exercise_id": u(exercise).wire,
        "planned_exercise_id": NSNull(), "planned_set_id": planned.map { u($0).wire } as Any, "position": position,
        "reps": reps, "weight_kg": kg as Any, "rpe": NSNull(), "completed_at": at,
    ])
}

/// A test value from JSON. Nil optionals become `null`.
func decodedJSON<T: Decodable>(_ object: [String: Any]) -> T {
    func plain(_ value: Any) -> Any {
        if let list = value as? [Any] { return list.map(plain) }
        if let map = value as? [String: Any] { return map.mapValues(plain) }
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            return mirror.children.first.map { plain($0.value) } ?? NSNull()
        }
        return value
    }
    do {
        let data = try JSONSerialization.data(withJSONObject: plain(object))
        return try JSONDecoder().decode(T.self, from: data)
    } catch {
        fatalError("Bad test value: \(error)")
    }
}
