import Foundation

/// Port of the labels of `domain/exercises/muscles.ts` and `schema.ts`, and of `formatHistorySet`.
public enum ExerciseText {
    public static func label(_ muscle: ServerValue<Muscle>) -> String {
        guard let muscle = muscle.value else { return muscle.rawValue }
        return switch muscle {
        case .abdominals: "Abdominals"
        case .abductors: "Abductors"
        case .adductors: "Adductors"
        case .biceps: "Biceps"
        case .calves: "Calves"
        case .chest: "Chest"
        case .forearms: "Forearms"
        case .glutes: "Glutes"
        case .hamstrings: "Hamstrings"
        case .lats: "Lats"
        case .lowerBack: "Lower back"
        case .middleBack: "Middle back"
        case .neck: "Neck"
        case .quadriceps: "Quadriceps"
        case .shoulders: "Shoulders"
        case .traps: "Traps"
        case .triceps: "Triceps"
        }
    }

    /// Nil is "Unknown", an empty list "None".
    public static func muscleList(_ muscles: [ServerValue<Muscle>]?) -> String {
        guard let muscles else { return "Unknown" }
        return muscles.isEmpty ? "None" : muscles.map(label).joined(separator: ", ")
    }

    /// "Chest, barbell".
    public static func detail(_ item: some SearchableExercise) -> String {
        detail(muscles: item.primaryMuscles, equipment: item.equipment)
    }

    static func detail(muscles: [ServerValue<Muscle>]?, equipment: String?) -> String {
        let parts = [(muscles ?? []).map(label).joined(separator: ", "), Equipment.label(equipment)?.lowercased() ?? ""]
            .filter { !$0.isEmpty }
        return parts.isEmpty ? "No details" : parts.joined(separator: ", ")
    }

    /// The order the categories are listed in.
    public static let categoryOrder: [ExerciseCategory] = [
        .upperPush, .upperPull, .lower, .core, .fullBody, .olympic, .conditioning, .mobility, .other,
    ]

    public static func label(_ category: ServerValue<ExerciseCategory>) -> String {
        guard let category = category.value else { return category.rawValue }
        return switch category {
        case .upperPush: "Upper push"
        case .upperPull: "Upper pull"
        case .lower: "Lower body"
        case .core: "Core"
        case .fullBody: "Full body"
        case .olympic: "Olympic lifts"
        case .conditioning: "Conditioning"
        case .mobility: "Mobility"
        case .other: "Other"
        }
    }

    /// "5 × 60 kg · RPE 8". A set without a weight is bodyweight, "8 × BW", never 0.
    public static func formatHistorySet(_ set: PlainSet, _ unit: WeightUnit) -> String {
        let weight = set.weightKg.map { UnitFormat.formatWeight($0, unit) } ?? "BW"
        let base = "\(set.reps) × \(weight)"
        return set.rpe.map { "\(base) · RPE \(JSNumber.string($0))" } ?? base
    }
}
