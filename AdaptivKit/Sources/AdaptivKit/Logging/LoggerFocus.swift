import Foundation

// Port of `domain/sessions/logger-focus.ts`: which exercise the logger shows open. The initials of its
// badge are `SessionText.exerciseInitials`.

public enum LoggerFocus {
    public enum UnitKey: Sendable, Hashable {
        case block(UUID)
        case superset(UUID)
    }

    /// One exercise card, or all members of one superset.
    public struct Unit: Sendable, Equatable, Identifiable {
        public let key: UnitKey
        public let supersetId: UUID?
        public var blocks: [LogBlock]

        public var id: UnitKey { key }
    }

    /// The athlete's choice of open unit, with the active unit it was made for.
    public struct OpenChoice: Sendable, Equatable {
        public var forActive: UnitKey?
        public var key: UnitKey?

        public init(forActive: UnitKey?, key: UnitKey?) {
            self.forActive = forActive
            self.key = key
        }
    }

    public struct Progress: Sendable, Equatable {
        public let done: Int
        public let total: Int
    }

    public struct Round: Sendable, Equatable {
        public let round: Int
        public let rounds: Int
    }

    public static func units(_ blocks: [LogBlock]) -> [Unit] {
        var result: [Unit] = []
        for block in blocks {
            if let superset = block.supersetId, result.last?.supersetId == superset {
                result[result.count - 1].blocks.append(block)
            } else {
                result.append(
                    Unit(
                        key: block.supersetId.map(UnitKey.superset) ?? .block(block.id),
                        supersetId: block.supersetId, blocks: [block]))
            }
        }
        return result
    }

    /// Logged rows, and unlogged ones unless removed.
    public static func liveRows(_ block: LogBlock, removed: Removals) -> [LogRow] {
        if removed.isRemoved(block) { return [] }
        return block.rows.filter { $0.isLogged || !removed.isRemoved($0) }
    }

    public static func progress(_ block: LogBlock, removed: Removals) -> Progress {
        let rows = liveRows(block, removed: removed)
        return Progress(done: rows.filter(\.isLogged).count, total: rows.count)
    }

    public static func progress(_ unit: Unit, removed: Removals) -> Progress {
        let all = unit.blocks.map { progress($0, removed: removed) }
        return Progress(done: all.reduce(0) { $0 + $1.done }, total: all.reduce(0) { $0 + $1.total })
    }

    /// Every live set is logged and there is at least one.
    public static func isDone(_ unit: Unit, removed: Removals) -> Bool {
        let p = progress(unit, removed: removed)
        return p.total > 0 && p.done == p.total
    }

    /// The first unit with an open set; nil when nothing is left.
    public static func activeKey(_ units: [Unit], removed: Removals) -> UnitKey? {
        units.first { unit in unit.blocks.contains { !NextSet.openRows($0, removed: removed).isEmpty } }?.key
    }

    /// The choice while the active unit is the one it was made for, else the active unit.
    public static func openKey(_ choice: OpenChoice?, active: UnitKey?) -> UnitKey? {
        if let choice, choice.forActive == active { return choice.key }
        return active
    }

    /// "Round n of m" of a superset; nil when no member has a live set.
    public static func supersetRound(_ blocks: [LogBlock], removed: Removals) -> Round? {
        let live = blocks.map { liveRows($0, removed: removed) }
        let rounds = live.map(\.count).max() ?? 0
        if rounds == 0 { return nil }
        for r in 0..<rounds where live.contains(where: { $0.indices.contains(r) && !$0[r].isLogged }) {
            return Round(round: r + 1, rounds: rounds)
        }
        return Round(round: rounds, rounds: rounds)
    }

    private static func plural(_ count: Int, _ word: String) -> String {
        "\(count) \(word)\(count == 1 ? "" : "s")"
    }

    /// "4 × 8 · RPE 8" from the plan, removed sets left out; only what every set shares. Nil without a plan.
    public static func schemeText(_ plan: LivePlanBlock?, removedSets: Set<UUID>) -> String? {
        let sets = plan?.sets.filter { !removedSets.contains($0.plannedSetId) } ?? []
        guard let first = sets.first else { return nil }
        let reps = first.reps.flatMap { value in sets.allSatisfy { $0.reps == value } ? value : nil }
        let rpe = first.rpe.flatMap { value in sets.allSatisfy { $0.rpe == value } ? value : nil }
        let parts = [
            reps.map { "\(sets.count) × \($0)" } ?? plural(sets.count, "set"),
            rpe.map { "RPE \(JSNumber.string($0))" },
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    /// The effort every set aims for, when it is the same.
    public static func sharedRpe(_ plan: LivePlanBlock?, removedSets: Set<UUID>) -> Double? {
        shared(plan, removedSets, \.rpe)
    }

    /// "4 × 8, 45 kg, RPE 8": only what every set shares. Nil without a plan.
    public static func planLine(_ plan: LivePlanBlock?, removedSets: Set<UUID>, unit: WeightUnit) -> String? {
        let count = plan?.sets.filter { !removedSets.contains($0.plannedSetId) }.count ?? 0
        guard count > 0 else { return nil }
        let parts = [
            shared(plan, removedSets, \.reps).map { "\(count) × \($0)" } ?? plural(count, "set"),
            shared(plan, removedSets, \.weightKg).map { UnitFormat.formatWeight($0, unit) },
            sharedRpe(plan, removedSets: removedSets).map { "RPE \(JSNumber.string($0))" },
        ]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }

    private static func shared<Value: Equatable>(
        _ plan: LivePlanBlock?, _ removedSets: Set<UUID>, _ value: (LivePlanBlock.PlanSet) -> Value?
    ) -> Value? {
        let sets = plan?.sets.filter { !removedSets.contains($0.plannedSetId) } ?? []
        guard let first = sets.first.flatMap(value), sets.allSatisfy({ value($0) == first }) else { return nil }
        return first
    }

    private static func topText(weightKg: Double?, reps: String, repCount: Double, unit: WeightUnit, verb: String) -> String {
        guard let weightKg else { return "\(verb) \(reps) \(repCount == 1 ? "rep" : "reps")" }
        return "\(verb) \(UnitFormat.formatWeight(weightKg, unit)) × \(reps)"
    }

    /// "last 28 kg × 10": the heaviest set of the latest earlier session; nil without one.
    public static func lastPerformanceText(_ performance: ExercisePerformance?, unit: WeightUnit) -> String? {
        var top: PlainSet?
        for set in performance?.sessions.first?.sets ?? [] {
            if let best = top {
                let weight = set.weightKg ?? -1
                let bestWeight = best.weightKg ?? -1
                if !(weight > bestWeight || (weight == bestWeight && set.reps > best.reps)) { continue }
            }
            top = set
        }
        guard let top else { return nil }
        return topText(
            weightKg: top.weightKg, reps: String(top.reps), repCount: Double(top.reps), unit: unit, verb: "last")
    }

    /// "top 82.5 kg × 8": the heaviest logged set of this session, weighed as Finish sends it.
    public static func topLoggedText(_ block: LogBlock, unit: WeightUnit) -> String? {
        var best: (kg: Double?, reps: Double)?
        for row in block.rows where row.isLogged {
            let reps = jsNumber(row.reps)
            guard reps.isFinite else { continue }
            let typed = typedNumber(row.weight).flatMap { $0.isFinite ? $0 : nil }
            let kg = row.exactKg ?? typed.map { UnitFormat.toKg($0, unit) }
            if let current = best {
                let weight = kg ?? -1
                let currentWeight = current.kg ?? -1
                if !(weight > currentWeight || (weight == currentWeight && reps > current.reps)) { continue }
            }
            best = (kg, reps)
        }
        guard let best else { return nil }
        return topText(
            weightKg: best.kg, reps: JSNumber.string(best.reps), repCount: best.reps, unit: unit, verb: "top")
    }

    /// The line of a collapsed card: "4 sets · top 82.5 kg × 8" once done, else the plan and the last time.
    public static func collapsedSubText(
        block: LogBlock, plan: LivePlanBlock?, performance: ExercisePerformance?, unit: WeightUnit,
        removed: Removals
    ) -> String {
        let p = progress(block, removed: removed)
        let parts: [String?] =
            p.total > 0 && p.done == p.total
            ? [plural(p.done, "set"), topLoggedText(block, unit: unit)]
            : [schemeText(plan, removedSets: removed.sets), lastPerformanceText(performance, unit: unit)]
        let text = parts.compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? plural(p.total, "set") : text
    }
}

/// JavaScript's `Number(text)`: blank is 0, anything unreadable is NaN.
func jsNumber(_ text: String) -> Double {
    switch PlanNumber.parse(text) {
    case .none: 0
    case .number(let value): value
    case .raw: .nan
    }
}

/// A set's typed value: nil when blank, NaN when not a number; a comma is a decimal point.
func typedNumber(_ text: String) -> Double? {
    if jsTrim(text).isEmpty { return nil }
    var text = text
    if let comma = text.firstIndex(of: ",") { text.replaceSubrange(comma...comma, with: ".") }
    return jsNumber(text)
}
