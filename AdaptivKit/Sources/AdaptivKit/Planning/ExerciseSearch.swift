import Foundation

/// What the search and the filters look at, in the library and in the picker.
public protocol SearchableExercise {
    var name: String { get }
    var equipment: String? { get }
    var primaryMuscles: [ServerValue<Muscle>]? { get }
}

extension ExerciseItem: SearchableExercise {}
extension PickerExercise: SearchableExercise {}

/// The search and the two filters. The equipment and the muscles are not in the names, and are found all the same:
/// "dumbbell bench press" finds the bench press that is done with dumbbells.
public struct ExerciseSearch: Sendable, Equatable {
    public var query = ""
    public var muscle: Muscle?
    public var equipment: Equipment?

    public init(query: String = "", muscle: Muscle? = nil, equipment: Equipment? = nil) {
        self.query = query
        self.muscle = muscle
        self.equipment = equipment
    }

    public var isFiltered: Bool { muscle != nil || equipment != nil }

    /// The order the muscles are offered in, from the chest down.
    public static let muscles: [Muscle] = [
        .chest, .shoulders, .triceps, .lats, .middleBack, .traps, .lowerBack, .biceps, .forearms, .abdominals,
        .quadriceps, .hamstrings, .glutes, .calves, .adductors, .abductors, .neck,
    ]

    public func shows(_ exercise: some SearchableExercise) -> Bool {
        if let muscle, exercise.primaryMuscles?.contains(.known(muscle)) != true { return false }
        if let equipment, Equipment(stored: exercise.equipment) != equipment { return false }
        return Self.matches(query, exercise)
    }

    /// The ones shown: names that start with the search first, then by name, then by equipment.
    public func results<Exercise: SearchableExercise>(_ exercises: [Exercise]) -> [Exercise] {
        let search = Self.normalized(query)
        let locale = Locale(identifier: "en_US")
        return exercises.filter(shows).map { exercise in
            (starts: !search.isEmpty && Self.normalized(exercise.name).hasPrefix(search), exercise: exercise)
        }.sorted { a, b in
            if a.starts != b.starts { return a.starts }
            let names = a.exercise.name.compare(b.exercise.name, options: .caseInsensitive, locale: locale)
            if names != .orderedSame { return names == .orderedAscending }
            return (a.exercise.equipment ?? "") < (b.exercise.equipment ?? "")
        }.map(\.exercise)
    }

    /// Every word, in any order, in the name, the equipment or the main muscles.
    static func matches(_ query: String, _ exercise: some SearchableExercise) -> Bool {
        let muscles = (exercise.primaryMuscles ?? []).map(ExerciseText.label)
        let text = normalized(
            ([exercise.name, exercise.equipment ?? "", Equipment.label(exercise.equipment) ?? ""] + muscles)
                .joined(separator: " "))
        return matches(query, text: text)
    }

    /// - Parameter text: Normalized.
    static func matches(_ query: String, text: String) -> Bool {
        normalized(query).split(whereSeparator: \.isWhitespace).allSatisfy { word in
            // "dumbbells" also finds "dumbbell".
            let single = word.count > 3 && word.hasSuffix("s") ? word.dropLast() : word
            return text.range(of: String(single), options: .literal) != nil
        }
    }

    /// Without accents, in lower case.
    static func normalized(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark: continue
            default: scalars.append(scalar)
            }
        }
        return jsTrim(String(scalars).lowercased())
    }

    // MARK: - Filters

    /// The muscles and the equipment that some exercise has: a filter that finds nothing is not offered.
    public static func muscles(of exercises: [some SearchableExercise]) -> [Muscle] {
        let used = Set(exercises.flatMap { ($0.primaryMuscles ?? []).compactMap(\.value) })
        return muscles.filter(used.contains)
    }

    public static func equipment(of exercises: [some SearchableExercise]) -> [Equipment] {
        let used = Set(exercises.compactMap { Equipment(stored: $0.equipment) })
        return Equipment.allCases.filter(used.contains)
    }
}
