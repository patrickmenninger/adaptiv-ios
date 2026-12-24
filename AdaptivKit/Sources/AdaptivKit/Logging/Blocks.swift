import Foundation

// Port of `domain/sessions/blocks.ts`, and of the log's row and block (`local-log.ts`). The web app's
// "block key" is the block's id.

/// One set line of the logger, as typed. `setId` and `loggedAt` are set while it is logged; `setId` is
/// then the id the set is stored with.
public struct LogRow: Sendable, Equatable, Identifiable, Codable {
    /// Stable for the life of the log: the planned set's id, else the set's, else a new one.
    public var key: UUID
    public var setId: UUID?
    public var plannedSetId: UUID?
    public var reps: String
    /// In the display unit.
    public var weight: String
    public var rpe: String
    /// The stored kg behind the weight as loaded, sent back while the text is untouched, so that
    /// rounding for display never changes a planned or logged weight.
    public var loadedWeight: LoadedValue?
    public var loggedAt: Instant?

    public var id: UUID { key }

    public init(
        key: UUID = UUID(), setId: UUID? = nil, plannedSetId: UUID? = nil, reps: String = "",
        weight: String = "", rpe: String = "", loadedWeight: LoadedValue? = nil, loggedAt: Instant? = nil
    ) {
        self.key = key
        self.setId = setId
        self.plannedSetId = plannedSetId
        self.reps = reps
        self.weight = weight
        self.rpe = rpe
        self.loadedWeight = loadedWeight
        self.loggedAt = loggedAt
    }

    public var isLogged: Bool { setId != nil }

    /// The exact kg of an untouched loaded weight, else nil.
    public var exactKg: Double? {
        guard let loadedWeight, jsTrim(weight) == loadedWeight.display else { return nil }
        return loadedWeight.stored
    }
}

/// One exercise card. `supersetId` groups neighbouring blocks.
public struct LogBlock: Sendable, Equatable, Identifiable, Codable {
    /// The `session_exercises` row.
    public var id: UUID
    public var position: Int
    public var exerciseId: UUID
    /// Nil: added during the session.
    public var plannedExerciseId: UUID?
    /// The planned rest.
    public var restS: Int?
    public var supersetId: UUID?
    /// The exercise note.
    public var notes: String
    public var rows: [LogRow]

    public init(
        id: UUID = UUID(), position: Int = 0, exerciseId: UUID, plannedExerciseId: UUID? = nil, restS: Int? = nil,
        supersetId: UUID? = nil, notes: String = "", rows: [LogRow] = []
    ) {
        self.id = id
        self.position = position
        self.exerciseId = exerciseId
        self.plannedExerciseId = plannedExerciseId
        self.restS = restS
        self.supersetId = supersetId
        self.notes = notes
        self.rows = rows
    }
}

public enum SessionBlocks {
    private static func loaded(_ kg: Double?, _ unit: WeightUnit) -> (text: String, value: LoadedValue?) {
        guard let kg else { return ("", nil) }
        let text = JSNumber.string(UnitFormat.fromKg(kg, unit))
        return (text, LoadedValue(display: text, stored: kg))
    }

    private static func loggedRow(_ set: LoggedSet, _ unit: WeightUnit) -> LogRow {
        let weight = loaded(set.weightKg, unit)
        return LogRow(
            key: set.plannedSetId ?? set.id, setId: set.id, plannedSetId: set.plannedSetId, reps: String(set.reps),
            weight: weight.text, rpe: set.rpe.map(JSNumber.string) ?? "", loadedWeight: weight.value,
            loggedAt: set.completedAt)
    }

    /// One card per server block in position order. A planned block lists its planned sets (targets
    /// prefilled, logged values by planned set) then its logged extra sets; an unplanned block lists its
    /// logged sets. A logged set whose block is unknown is kept in a fallback block. A planned exercise
    /// without a block is not shown. Notes and supersets are the server block's.
    public static func build(
        _ blocks: [SessionBlock], plan: [LivePlanBlock], logged: [LoggedSet], unit: WeightUnit
    ) -> [LogBlock] {
        func ordered(_ sets: [LoggedSet]) -> [LoggedSet] { sets.sorted { $0.position < $1.position } }

        let sorted = blocks.sorted { $0.position < $1.position }
        var result = sorted.map { block -> LogBlock in
            let mine = ordered(logged.filter { $0.sessionExerciseId == block.id })
            let planned = block.plannedExerciseId.flatMap { id in plan.first { $0.plannedExerciseId == id } }
            var card = LogBlock(
                id: block.id, position: block.position, exerciseId: block.exerciseId,
                plannedExerciseId: block.plannedExerciseId, restS: planned?.restS, supersetId: block.supersetId,
                notes: block.notes ?? "")
            guard let planned else {
                card.rows = mine.map { loggedRow($0, unit) }
                return card
            }
            card.rows = planned.sets.map { target in
                if let done = mine.last(where: { $0.plannedSetId == target.plannedSetId }) {
                    return loggedRow(done, unit)
                }
                let weight = loaded(target.weightKg, unit)
                return LogRow(
                    key: target.plannedSetId, plannedSetId: target.plannedSetId,
                    reps: target.reps.map(String.init) ?? "", weight: weight.text,
                    rpe: target.rpe.map(JSNumber.string) ?? "", loadedWeight: weight.value)
            }
            card.rows += mine.filter { $0.plannedSetId == nil }.map { loggedRow($0, unit) }
            return card
        }

        let known = Set(sorted.map(\.id))
        for set in logged where !known.contains(set.sessionExerciseId) {
            if let index = result.firstIndex(where: { $0.id == set.sessionExerciseId }) {
                result[index].rows.append(loggedRow(set, unit))
            } else {
                result.append(
                    LogBlock(
                        id: set.sessionExerciseId, position: (result.last?.position ?? -1) + 1,
                        exerciseId: set.exerciseId, rows: [loggedRow(set, unit)]))
            }
        }
        return result
    }

    /// 1-based number of each block among the blocks of the same exercise, in display order.
    public static func occurrenceNumbers(_ blocks: [LogBlock]) -> [UUID: Int] {
        var seen: [UUID: Int] = [:]
        var result: [UUID: Int] = [:]
        for block in blocks {
            let number = (seen[block.exerciseId] ?? 0) + 1
            seen[block.exerciseId] = number
            result[block.id] = number
        }
        return result
    }

    /// "Bench Press" for the first card of an exercise, "Bench Press · 2" for the second.
    public static func label(_ name: String, occurrence: Int) -> String {
        occurrence >= 2 ? "\(name) · \(occurrence)" : name
    }
}
