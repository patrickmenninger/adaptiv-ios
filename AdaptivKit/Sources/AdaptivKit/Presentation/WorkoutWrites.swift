import Foundation

// What a write of the workout screen or the session screen came to. A write is never sent twice:
// when the answer is lost, the state read afterwards decides.

/// A write offered on a planned workout.
public enum WorkoutCommand: Sendable, Equatable {
    case start
    case reschedule(date: CalendarDate, reason: String?, expectedRevision: Int)
    case skip(reason: String)
    case unskip
    case delete(expectedRevision: Int)
}

/// The workout read again after a failed write.
public enum WorkoutReadBack: Sendable, Equatable {
    case found(WorkoutViewData)
    /// It answers 404.
    case gone
    case failed
}

public enum WorkoutWriteResult: Sendable, Equatable {
    /// Saved. `sessionId` is the session to open after a start.
    case done(sessionId: UUID?)
    case failed
}

public enum WorkoutWrites {
    /// What a failed write came to. Only an uncertain one can turn out to have been saved, and only
    /// when the fresh state proves it.
    public static func result(
        of command: WorkoutCommand, failure: WriteFailure, readBack: WorkoutReadBack
    ) -> WorkoutWriteResult {
        guard case .uncertain = failure else { return .failed }
        switch (command, readBack) {
        case (.start, .found(let view)):
            return view.activeSession.map { .done(sessionId: $0.id) } ?? .failed
        case (.reschedule(let date, _, let expected), .found(let view)):
            let saved = view.workout.revision > expected && view.workout.scheduledDate == date
            return saved ? .done(sessionId: nil) : .failed
        case (.skip, .found(let view)):
            return view.workout.status.value == .skipped ? .done(sessionId: nil) : .failed
        case (.unskip, .found(let view)):
            return view.workout.status.value == .planned ? .done(sessionId: nil) : .failed
        case (.delete, .gone):
            return .done(sessionId: nil)
        default:
            return .failed
        }
    }

    /// Whether a discard with a lost answer happened: the session is no longer the running one.
    /// - Parameter readBack: Nil when reading again failed.
    public static func isDiscarded(
        _ sessionId: UUID, failure: WriteFailure, readBack: ActiveSessionViewData?
    ) -> Bool {
        guard case .uncertain = failure, let readBack else { return false }
        return readBack.session?.id != sessionId
    }

    // MARK: - Typed input

    public static let skipReasonLimit = 1000
    public static let rescheduleReasonLimit = 500

    /// The text cut to `limit` as a web input counts it (UTF-16), without splitting a character.
    public static func limited(_ text: String, to limit: Int) -> String {
        if text.utf16.count <= limit { return text }
        var result = ""
        var count = 0
        for character in text {
            count += character.utf16.count
            if count > limit { break }
            result.append(character)
        }
        return result
    }

    /// A skip needs a reason; nil while there is none.
    public static func skipReason(_ text: String) -> String? {
        let trimmed = jsTrim(text)
        return trimmed.isEmpty ? nil : limited(trimmed, to: skipReasonLimit)
    }

    /// The optional reason of a reschedule.
    public static func rescheduleReason(_ text: String) -> String? {
        let trimmed = jsTrim(text)
        return trimmed.isEmpty ? nil : limited(trimmed, to: rescheduleReasonLimit)
    }
}
