import Foundation

// The client's part of `domain/sessions/previous.ts`; the server groups the sessions.

public enum PreviousSets {
    /// "5 × 100 kg, 8 reps": a set without a weight reads as bodyweight reps.
    public static func line(_ sets: [PlainSet], unit: WeightUnit) -> String {
        sets.map { set in
            set.weightKg.map { "\(set.reps) × \(UnitFormat.formatWeight($0, unit))" } ?? "\(set.reps) reps"
        }.joined(separator: ", ")
    }

    /// "70 × 8", or "9 reps" with body weight.
    public static func short(_ set: PlainSet, unit: WeightUnit) -> String {
        set.weightKg.map { "\(JSNumber.string(UnitFormat.fromKg($0, unit))) × \(set.reps)" } ?? "\(set.reps) reps"
    }

    /// The logger's two-line cell: ("205 lb", "20 reps"); without a weight "BW".
    public static func cell(_ set: PlainSet, unit: WeightUnit) -> (weight: String, reps: String) {
        (
            set.weightKg.map { UnitFormat.formatWeight($0, unit) } ?? SessionText.bodyweight,
            "\(set.reps) \(set.reps == 1 ? "rep" : "reps")"
        )
    }

    /// The exercises that still need their earlier sets: each once, not known and not asked for yet.
    public static func missingIds(_ exerciseIds: [UUID], known: Set<UUID>, requested: Set<UUID>) -> [UUID] {
        var seen = known.union(requested)
        return exerciseIds.filter { seen.insert($0).inserted }
    }
}
