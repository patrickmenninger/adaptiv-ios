import Foundation

// Ports of `formatSetSummary` and `formatRest` (`domain/plan/format.ts`) and of
// `plannedStrengthStats` (`domain/sessions/view-stats.ts`).

public struct PlannedStrengthStats: Sendable, Equatable {
    public let exercises: Int
    public let sets: Int
    /// App-calculated; `CardioPlan.missing` when no set has both reps and weight.
    public let volume: String
}

public enum StrengthPlan {
    /// "5–8 reps @ 100 kg · RPE 8", "@ 40 kg", "No targets".
    public static func setSummary(
        reps: Int?, repsMax: Int?, weightKg: Double?, rpe: Double?, unit: WeightUnit
    ) -> String {
        let repsText = reps.map { low in
            if let repsMax, repsMax != low { return "\(low)–\(repsMax) reps" }
            return "\(low) reps"
        }
        let load = weightKg.map { UnitFormat.formatWeight($0, unit) }
        let main: String? =
            switch (repsText, load) {
            case (.some(let reps), .some(let load)): "\(reps) @ \(load)"
            case (.some(let reps), nil): reps
            case (nil, .some(let load)): "@ \(load)"
            case (nil, nil): nil
            }
        let parts = [main, rpe.map { "RPE \(JSNumber.string($0))" }].compactMap { $0 }
        return parts.isEmpty ? "No targets" : parts.joined(separator: " · ")
    }

    public static func setSummary(_ set: PlannedSet, unit: WeightUnit) -> String {
        setSummary(
            reps: set.targetReps, repsMax: set.targetRepsMax, weightKg: set.targetWeightKg, rpe: set.targetRpe,
            unit: unit)
    }

    /// "Rest 2:00".
    public static func rest(_ seconds: Int) -> String {
        "Rest \(DurationText.format(seconds: Double(seconds)))"
    }

    public static func stats(_ exercises: [PlannedExercise], unit: WeightUnit) -> PlannedStrengthStats {
        stats(exercises.map { $0.plannedSets.map { ($0.targetReps, $0.targetWeightKg) } }, unit: unit)
    }

    /// - Parameter exercises: The (reps, weight) targets of each exercise's sets.
    static func stats(_ exercises: [[(Int?, Double?)]], unit: WeightUnit) -> PlannedStrengthStats {
        let sets = exercises.flatMap { $0 }
        let counted = sets.compactMap { reps, weight -> Double? in
            guard let reps, let weight else { return nil }
            return Double(reps) * weight
        }
        return PlannedStrengthStats(
            exercises: exercises.count, sets: sets.count,
            volume: counted.isEmpty ? CardioPlan.missing : UnitFormat.formatVolume(counted.reduce(0, +), unit))
    }
}
