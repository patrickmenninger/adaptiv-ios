import Foundation

/// The fields of the exercise form, named as the API names them.
public enum ExerciseFormField: String, Sendable, CaseIterable {
    case name, category, equipment, instructions
    case defaultRest = "default_rest_s"
    case primaryMuscles = "primary_muscles"
    case secondaryMuscles = "secondary_muscles"
}

/// What the add and edit form holds: the web app's `exercise-form.tsx`. A category or muscle from a
/// newer server is kept as it came.
public struct ExerciseForm: Sendable, Equatable {
    public var name = ""
    public var category = ServerValue<ExerciseCategory>.known(.other)
    public var equipment = ""
    /// Whole seconds, as typed.
    public var rest = ""
    public var instructions = ""
    public var primaryMuscles: Set<ServerValue<Muscle>> = []
    public var secondaryMuscles: Set<ServerValue<Muscle>> = []

    public static let nameLimit = 120
    public static let equipmentLimit = 60
    public static let instructionsLimit = 4000
    public static let restRange = 0...3600

    /// The order the muscles are offered and sent in.
    public static let muscleOrder: [Muscle] = [
        .abdominals, .abductors, .adductors, .biceps, .calves, .chest, .forearms, .glutes, .hamstrings,
        .lats, .lowerBack, .middleBack, .neck, .quadriceps, .shoulders, .traps, .triceps,
    ]

    /// An empty form, for a new exercise.
    public init() {}

    public init(_ exercise: ExerciseItem) {
        name = exercise.name
        category = exercise.category
        equipment = exercise.equipment ?? ""
        rest = exercise.defaultRestS.map(String.init) ?? ""
        instructions = exercise.instructions ?? ""
        primaryMuscles = Set(exercise.primaryMuscles ?? [])
        secondaryMuscles = Set(exercise.secondaryMuscles ?? [])
    }

    /// The categories to choose from, with the current one if this build does not know it.
    public var categoryOptions: [ServerValue<ExerciseCategory>] {
        let known = ExerciseText.categoryOrder.map { ServerValue<ExerciseCategory>.known($0) }
        return known.contains(category) ? known : known + [category]
    }

    /// The known muscles, then the ones only the selection knows.
    public static func muscleOptions(_ selected: Set<ServerValue<Muscle>>) -> [ServerValue<Muscle>] {
        muscleOrder.map { ServerValue<Muscle>.known($0) }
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
        if trimmed(equipment).utf16.count > Self.equipmentLimit {
            problems[.equipment] = "Use at most \(Self.equipmentLimit) characters"
        }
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
            name: trimmed(name), category: category, equipment: optional(equipment), defaultRestS: restSeconds,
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

    /// For an edit of one field. An archived name belongs to the name that was typed.
    public mutating func clear(_ field: ExerciseFormField) {
        fields[field] = nil
        if field == .name { archivedExerciseId = nil }
        if fields.isEmpty, message == Self.fixFields { message = nil }
    }
}
