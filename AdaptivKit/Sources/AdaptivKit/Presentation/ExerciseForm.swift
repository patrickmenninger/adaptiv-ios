import Foundation

/// The fields of the exercise form, named as the API names them. The category is worked out, not asked for.
public enum ExerciseFormField: String, Sendable, CaseIterable {
    case name, category, equipment, instructions
    case defaultRest = "default_rest_s"
    case primaryMuscles = "primary_muscles"
    case secondaryMuscles = "secondary_muscles"
}

/// What the add and edit form holds. The muscles and the equipment are categories, so they are chosen, not typed in
/// the name. A muscle from a newer server is kept as it came.
public struct ExerciseForm: Sendable, Equatable {
    public var name = ""
    public var equipment: Equipment?
    /// Whole seconds, as typed.
    public var rest = ""
    public var instructions = ""
    public var primaryMuscles: Set<ServerValue<Muscle>> = []
    public var secondaryMuscles: Set<ServerValue<Muscle>> = []
    /// What the exercise had: kept while its muscles or its equipment stay as they are.
    private var original: ExerciseItem?

    public static let nameLimit = 120
    public static let instructionsLimit = 4000
    public static let restRange = 0...3600

    /// An empty form, for a new exercise.
    public init() {}

    /// For a new exercise from what was searched for: "barbell bench press" is a "Bench press" with a barbell.
    public init(searched text: String) {
        name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        moveEquipmentOutOfName()
        name = name.prefix(1).uppercased() + name.dropFirst()
    }

    public init(_ exercise: ExerciseItem) {
        original = exercise
        name = exercise.name
        equipment = Equipment(stored: exercise.equipment)
        rest = exercise.defaultRestS.map(String.init) ?? ""
        instructions = exercise.instructions ?? ""
        primaryMuscles = Set(exercise.primaryMuscles ?? [])
        secondaryMuscles = Set(exercise.secondaryMuscles ?? [])
    }

    /// "Dumbbell bench press" becomes "Bench press", with dumbbells unless other equipment is chosen already. A name
    /// that is nothing but the equipment stays.
    public mutating func moveEquipmentOutOfName() {
        let words = name.split(whereSeparator: \.isWhitespace).map(String.init)
        let named = words.map { Equipment.named(ExerciseSearch.normalized($0)) }
        guard let found = named.compactMap({ $0 }).first, equipment == nil || equipment == found else { return }
        let rest = zip(words, named).filter { $0.1 != found }.map(\.0)
        guard !rest.isEmpty else { return }
        equipment = found
        let text = rest.joined(separator: " ")
        name = text.prefix(1).uppercased() + text.dropFirst()
    }

    /// The server's own grouping, which the coach's rules use. It follows from the main muscles.
    private var category: ServerValue<ExerciseCategory> {
        if let original, Set(original.primaryMuscles ?? []) == primaryMuscles { return original.category }
        let groups = Set(primaryMuscles.compactMap(\.value).map(Self.group))
        guard let only = groups.first else { return .known(.other) }
        return .known(groups.count == 1 ? only : .fullBody)
    }

    private static func group(_ muscle: Muscle) -> ExerciseCategory {
        switch muscle {
        case .chest, .shoulders, .triceps: .upperPush
        case .lats, .middleBack, .traps, .biceps, .forearms: .upperPull
        case .quadriceps, .hamstrings, .glutes, .calves, .adductors, .abductors: .lower
        case .abdominals, .lowerBack: .core
        case .neck: .other
        }
    }

    /// An older word, such as "e-z curl bar", stays as long as nothing else is chosen.
    private var storedEquipment: String? {
        if let original, equipment == Equipment(stored: original.equipment) { return original.equipment }
        return equipment?.rawValue
    }

    /// The known muscles, then the ones only the selection knows.
    public static func muscleOptions(_ selected: Set<ServerValue<Muscle>>) -> [ServerValue<Muscle>] {
        ExerciseSearch.muscles.map { ServerValue<Muscle>.known($0) }
            + selected.filter { $0.value == nil }.sorted { $0.rawValue < $1.rawValue }
    }

    /// Why the form cannot be sent; empty when it can. Lengths are counted as the server counts them.
    public var problems: [ExerciseFormField: String] {
        var problems: [ExerciseFormField: String] = [:]
        let name = trimmed(name)
        if name.isEmpty {
            problems[.name] = "Enter a name"
        } else if name.utf16.count > Self.nameLimit {
            problems[.name] = "Use at most \(Self.nameLimit) characters"
        }
        if equipment == nil { problems[.equipment] = "Choose the equipment" }
        if primaryMuscles.isEmpty { problems[.primaryMuscles] = "Choose at least one muscle" }
        if trimmed(instructions).utf16.count > Self.instructionsLimit {
            problems[.instructions] = "Use at most \(Self.instructionsLimit) characters"
        }
        if !trimmed(rest).isEmpty, restSeconds == nil {
            problems[.defaultRest] = "Enter whole seconds from 0 to 3600"
        }
        return problems
    }

    /// Nil when there are problems. An empty optional field is nil; a rest of 0 is a value.
    public var body: ExerciseBody? {
        guard problems.isEmpty else { return nil }
        return ExerciseBody(
            name: trimmed(name), category: category, equipment: storedEquipment, defaultRestS: restSeconds,
            instructions: optional(instructions), primaryMuscles: muscles(primaryMuscles),
            secondaryMuscles: muscles(secondaryMuscles))
    }

    private var restSeconds: Int? {
        Int(trimmed(rest)).flatMap { Self.restRange.contains($0) ? $0 : nil }
    }

    private func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func optional(_ text: String) -> String? {
        let text = trimmed(text)
        return text.isEmpty ? nil : text
    }

    private func muscles(_ selected: Set<ServerValue<Muscle>>) -> [ServerValue<Muscle>]? {
        let ordered = Self.muscleOptions(selected).filter(selected.contains)
        return ordered.isEmpty ? nil : ordered
    }
}

/// What the form says about a save that did not go through.
public struct ExerciseFormErrors: Sendable, Equatable {
    public private(set) var fields: [ExerciseFormField: String] = [:]
    /// What belongs to no field.
    public private(set) var message: String?
    /// The archived exercise that has the name, which can be restored.
    public private(set) var archivedExerciseId: UUID?

    public static let fixFields = "Please fix the highlighted fields."

    public init() {}

    /// What the form itself found.
    public init(problems: [ExerciseFormField: String]) {
        fields = problems
        message = problems.isEmpty ? nil : Self.fixFields
    }

    /// A conflict is always the name. A refusal names its fields in `issues` and has one sentence for
    /// each in `details`, in the same order.
    public init(_ failure: WriteFailure) {
        switch failure {
        case .conflict(_, let archived):
            fields = [.name: failure.userFacingError.message]
            message = Self.fixFields
            archivedExerciseId = archived
        case .refused(let sentence, let details, let issues):
            var names: [String] = []
            for issue in issues {
                if case .key(let name) = issue.path.first, !names.contains(name) { names.append(name) }
            }
            var rest = details
            if names.count == details.count {
                rest = []
                for (name, detail) in zip(names, details) {
                    if let field = ExerciseFormField(rawValue: name) {
                        fields[field] = detail
                    } else {
                        rest.append(detail)
                    }
                }
            }
            let first = sentence.flatMap { $0.isEmpty ? nil : $0 } ?? failure.userFacingError.message
            message = ([first] + rest).joined(separator: "\n")
        default:
            message = failure.userFacingError.message
        }
    }

    /// For an edit of one field. An archived exercise belongs to the name and the equipment that were sent.
    public mutating func clear(_ field: ExerciseFormField) {
        fields[field] = nil
        if field == .name || field == .equipment, archivedExerciseId != nil {
            archivedExerciseId = nil
            fields[.name] = nil
        }
        if fields.isEmpty, message == Self.fixFields { message = nil }
    }
}
