import Foundation

// The client rules of `domain/sessions/deviations.ts`; the labels are `SessionText.deviationLabel`.

extension DeviationKind {
    /// Offered by "note a change"; removals have their own flow.
    public static var noteKinds: [DeviationKind] {
        allCases.filter { $0 != .removedExercise && $0 != .removedSet }
    }
}

public enum DeviationRules {
    /// The longest reason, as JavaScript counts (UTF-16).
    public static let maxReason = 1000

    public struct ReasonProblem: Error, Sendable, Equatable {
        public let message: String
    }

    /// A reason for ending early or removing something planned: trimmed, required, at most 1000.
    public static func requiredReason(_ text: String) throws(ReasonProblem) -> String {
        let reason = jsTrim(text)
        if reason.isEmpty { throw ReasonProblem(message: "Enter a reason.") }
        if reason.utf16.count > maxReason {
            throw ReasonProblem(message: "The reason must be at most \(maxReason) characters.")
        }
        return reason
    }

    /// What happened, of a noted change: trimmed, required, at most 1000.
    public static func requiredNote(_ text: String) throws(ReasonProblem) -> String {
        let note = jsTrim(text)
        if note.isEmpty { throw ReasonProblem(message: "Describe the change.") }
        if note.utf16.count > maxReason {
            throw ReasonProblem(message: "The description must be at most \(maxReason) characters.")
        }
        return note
    }

    private static func detail(_ details: [String: JSONValue], _ key: String) -> String? {
        guard let text = details[key]?.stringValue, !text.isEmpty else { return nil }
        return text
    }

    /// The exercise id a `removed_exercise` was replaced by.
    public static func replacedBy(_ details: [String: JSONValue]) -> String? {
        detail(details, "replaced_by_exercise_id")
    }

    /// The id of the block a replace added.
    public static func replacementBlockId(_ details: [String: JSONValue]) -> String? {
        detail(details, "replacement_block_id")
    }
}
