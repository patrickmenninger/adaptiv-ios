import Foundation

/// The notes of a finished workout, saved as they are typed: one save at a time, the newest value
/// wins, and nothing the server answers replaces what is not saved yet. The caller does the sending.
public struct NotesAutosave: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case idle, saving, saved
        case failed(String)
    }

    /// What the fields show.
    public private(set) var value: SessionNotesInput
    public private(set) var status = Status.idle
    /// Moves with every change made here, so that an answer asked for before it is not applied.
    public private(set) var mark = 0
    /// What the server holds; nil when a save failed and it is not known.
    private var stored: SessionNotesInput?
    private var sending: SessionNotesInput?

    public init(_ server: SessionNotesInput) {
        value = server
        stored = server
    }

    public var isDirty: Bool { stored.map { !Self.same(value, $0) } ?? true }
    public var isSending: Bool { sending != nil }

    public mutating func edit(_ new: SessionNotesInput) {
        guard new != value else { return }
        value = new
        mark += 1
        if status == .saved { status = .idle }
    }

    /// What to send now; nil while a save is on its way or nothing is unsaved.
    public mutating func begin() -> SessionNotesInput? {
        guard sending == nil, isDirty else { return nil }
        sending = value
        status = .saving
        return value
    }

    public mutating func succeeded() {
        guard let sent = sending else { return }
        sending = nil
        stored = sent
        mark += 1
        status = isDirty ? .idle : .saved
    }

    public mutating func failed(_ message: String) {
        sending = nil
        // It may have been stored all the same.
        stored = nil
        mark += 1
        status = .failed(message)
    }

    /// The notes of a fresh answer.
    /// - Parameter since: `mark` as it was when the answer was asked for.
    public mutating func loaded(_ server: SessionNotesInput, since: Int) {
        guard sending == nil, since == mark else { return }
        if Self.same(value, server) {
            // Kept as typed: the server trims, and replacing the text would take a space from under the cursor.
            stored = server
            if case .failed = status { status = .saved }
        } else if isDirty {
            stored = server
        } else {
            value = server
            stored = server
            status = .idle
        }
    }

    /// Compared as the server stores it: text trimmed, "" as not set.
    static func same(_ a: SessionNotesInput, _ b: SessionNotesInput) -> Bool {
        a.perceivedEffortRpe == b.perceivedEffortRpe && a.feeling == b.feeling && a.fatigue == b.fatigue
            && a.painLevel == b.painLevel && jsTrim(a.notes ?? "") == jsTrim(b.notes ?? "")
    }
}
