import Foundation

// "What your coach knows": the web app's `coach/memory` page and its delete.

public struct CoachMemoryPage: Sendable, Equatable {
    public struct Note: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let title: String
        /// Plain text.
        public let body: String
        /// "Based on … · updated … · goal".
        public let meta: String
        public let retiredReason: String?
    }

    public struct Group: Sendable, Equatable, Identifiable {
        public let title: String
        public let notes: [Note]
        public var id: String { title }
    }

    public static let title = "What your coach knows"
    public static let subtitle = "Notes your coach keeps between weekly reviews. Delete anything that's wrong."
    public static let deletedText = "Note deleted. Your coach won't see it again."
    public static let emptyTitle = "Your coach hasn't saved anything yet."
    public static let emptyHint = "Notes appear after weekly reviews."
    public static let footnote = "These are your coach's notes from your training data, not medical advice."
    public static let deleteLabel = "Delete"
    public static let confirmText = "Delete this note? Your coach won't see it again. This can't be undone."
    public static let confirmLabel = "Delete note"
    public static let deletingLabel = "Deleting…"
    public static let keepLabel = "Keep"

    public static func deleteAccessibilityLabel(_ title: String) -> String { "Delete \"\(title)\"" }

    private static let categories: [(MemoryViewData.Category, String)] = [
        (.injury, "Injuries"), (.health, "Health"), (.trainingResponse, "How you respond to training"),
        (.recovery, "Recovery"), (.performance, "Performance"), (.schedule, "Schedule"),
        (.preferences, "Preferences"), (.other, "Other"),
    ]

    /// The notes in use, by category.
    public let groups: [Group]
    public let retired: [Note]

    public var retiredTitle: String { "No longer used (\(retired.count))" }

    /// - Parameter hidden: Notes already deleted, which a copy from before still holds.
    public init(_ view: MemoryViewData, hiding hidden: Set<UUID> = []) {
        let notes = view.notes.filter { !hidden.contains($0.id) }
        let active = notes.filter { $0.status.value == .active }
        groups = Self.categories.compactMap { category, title in
            // A category from a newer server is shown under "Other", so that its note can be deleted.
            let found = active.filter { ($0.category.value ?? .other) == category }
            return found.isEmpty
                ? nil : Group(title: title, notes: found.map { Self.note($0, timeZone: view.timezone) })
        }
        retired = notes.filter { $0.status.value != .active }.map { Self.note($0, timeZone: view.timezone) }
    }

    private static func note(_ note: MemoryViewData.Note, timeZone: String) -> Note {
        let day = { (date: CalendarDate) in DateText.formatCalendarDate(date.description) }
        var evidence: String?
        if let from = note.evidenceFrom, let to = note.evidenceTo, from != to {
            evidence = "\(day(from)) – \(day(to))"
        } else if let only = note.evidenceFrom ?? note.evidenceTo {
            evidence = day(only)
        }
        let updated = DateText.today(in: timeZone, now: note.updatedAt.date).map { "updated \(day($0))" }
        let meta = [evidence.map { "Based on \($0)" }, updated, note.goalName]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        let reason = note.status.value == .active ? nil : note.retiredReason.flatMap { $0.isEmpty ? nil : $0 }
        return Note(
            id: note.id, title: note.title, body: note.body, meta: meta,
            retiredReason: reason.map { "No longer used: \($0)" })
    }
}

/// What came of a delete that did not answer with success. It is never sent again by itself.
public enum CoachMemoryDelete: Sendable, Equatable {
    /// The note is gone: say so.
    case deleted
    /// It was gone before: it only leaves the list.
    case gone
    case failed(String)

    public static let unsentText =
        "The note was not deleted because the server could not be reached. Check your connection and try again."
    public static let failedText = "Could not delete the note. Try again."
    public static let unsureText = "The note may have been deleted. Check your notes before trying again."

    /// - Parameter memory: Read again after a lost answer; nil if it could not be read.
    public static func outcome(of failure: WriteFailure, note: UUID, memory: MemoryViewData?) -> Self {
        switch failure {
        case .gone: .gone
        case .notSent: .failed(unsentText)
        case .uncertain:
            if let memory {
                memory.notes.contains { $0.id == note } ? .failed(failedText) : .deleted
            } else {
                .failed(unsureText)
            }
        case .refused, .conflict, .signedOut: .failed(failure.userFacingError.message)
        }
    }
}
