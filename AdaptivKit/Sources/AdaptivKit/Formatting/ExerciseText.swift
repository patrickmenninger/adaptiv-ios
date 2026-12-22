import Foundation

/// Exercises of one category, under its label.
public struct ExerciseSection: Sendable, Equatable, Identifiable {
    public let category: ServerValue<ExerciseCategory>
    public let title: String
    public let exercises: [ExerciseItem]

    public var id: String { category.rawValue }
}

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

    /// Non-empty sections in `categoryOrder`, then any category this build does not know, so that no
    /// exercise is hidden. The order within a section is kept.
    public static func sections(_ exercises: [ExerciseItem]) -> [ExerciseSection] {
        var categories = categoryOrder.map { ServerValue<ExerciseCategory>.known($0) }
        for exercise in exercises where !categories.contains(exercise.category) {
            categories.append(exercise.category)
        }
        return categories.compactMap { category in
            let inCategory = exercises.filter { $0.category == category }
            guard !inCategory.isEmpty else { return nil }
            return ExerciseSection(category: category, title: label(category), exercises: inCategory)
        }
    }

    /// "5 × 60 kg · RPE 8". A set without a weight is bodyweight, "8 × BW", never 0.
    public static func formatHistorySet(_ set: PlainSet, _ unit: WeightUnit) -> String {
        let weight = set.weightKg.map { UnitFormat.formatWeight($0, unit) } ?? "BW"
        let base = "\(set.reps) × \(weight)"
        return set.rpe.map { "\(base) · RPE \(JSNumber.string($0))" } ?? base
    }
}
