import Foundation

/// What an exercise is done with. It is a category of its own and not part of the name: "Bench press" with a
/// barbell and with dumbbells are two exercises.
public enum Equipment: String, Sendable, Hashable, CaseIterable {
    case barbell, dumbbell, cable, machine, kettlebell, bodyweight, other

    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// Nil without any. Words this app does not offer, such as "e-z curl bar", are "other".
    public init?(stored: String?) {
        let text = stored.map(ExerciseSearch.normalized) ?? ""
        if text.isEmpty { return nil }
        self = Self.named(text) ?? (text == "body only" ? .bodyweight : .other)
    }

    /// "barbell" and "barbells".
    static func named(_ word: String) -> Equipment? {
        allCases.first { $0 != .other && (word == $0.rawValue || word == "\($0.rawValue)s") }
    }

    /// "Barbell"; an older word as it was stored, "E-z curl bar". Nil without any.
    public static func label(_ stored: String?) -> String? {
        guard let kind = Equipment(stored: stored), let stored else { return nil }
        guard kind == .other else { return kind.title }
        let text = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// "Bench press", or "Bench press (dumbbell)" where another exercise beside it has the same name.
public enum ExerciseNames {
    public static func distinct(_ exercises: [(id: UUID, name: String, equipment: String?)]) -> [UUID: String] {
        var ids: [String: Set<UUID>] = [:]
        for exercise in exercises { ids[ExerciseSearch.normalized(exercise.name), default: []].insert(exercise.id) }
        return Dictionary(
            exercises.map { exercise in
                let isShared = (ids[ExerciseSearch.normalized(exercise.name)]?.count ?? 0) > 1
                let equipment = Equipment.label(exercise.equipment)?.lowercased()
                return (exercise.id, isShared ? equipment.map { "\(exercise.name) (\($0))" } ?? exercise.name : exercise.name)
            }, uniquingKeysWith: { first, _ in first })
    }

    static func distinct(_ exercises: [PlanExercise]) -> [UUID: String] {
        distinct(exercises.map { (id: $0.id, name: $0.name, equipment: $0.equipment) })
    }
}
