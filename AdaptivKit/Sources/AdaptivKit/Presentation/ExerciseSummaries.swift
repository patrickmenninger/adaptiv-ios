import Foundation

/// A library exercise as a row of the list.
public struct ExerciseRowSummary: Sendable, Equatable {
    public let title: String
    /// Equipment and primary muscles.
    public let meta: String
    public let isArchived: Bool

    public init(_ exercise: ExerciseItem) {
        title = exercise.name
        let muscles = exercise.primaryMuscles.flatMap {
            $0.isEmpty ? nil : $0.map(ExerciseText.label).joined(separator: ", ")
        }
        meta = [exercise.equipment, muscles ?? "Muscles not set"]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        isArchived = exercise.archived
    }

    public var accessibilityLabel: String {
        ([title, meta.replacingOccurrences(of: " · ", with: ", ")] + (isArchived ? ["Archived"] : []))
            .joined(separator: ", ")
    }
}

/// One session of an exercise's history.
public struct ExerciseHistoryRowSummary: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let title: String
    /// Nil for a timezone this device does not know.
    public let when: String?
    public let isIncomplete: Bool
    public let sets: [String]
    public let notes: [String]
    /// "Top set: 6 × 100 kg", or a dash when no set has a weight.
    public let topSet: String

    public init(_ entry: ExerciseDetailViewData.Entry, unit: WeightUnit, timeZone: String, now: Date = Date()) {
        id = entry.sessionId
        title = entry.title
        when = DateText.formatDateTime(entry.startedAt.date, timeZone: timeZone, now: now)
        isIncomplete = entry.status == .known(.incomplete)
        sets = entry.sets.map { ExerciseText.formatHistorySet($0, unit) }
        notes = entry.notes
        topSet = "Top set: " + (entry.topSet.map { ExerciseText.formatHistorySet($0, unit) } ?? "—")
    }

    /// The whole row as one spoken sentence.
    public var accessibilityLabel: String {
        let lines = [title, isIncomplete ? "Incomplete" : nil, when].compactMap { $0 }
            + sets + notes.map { "Note: \($0)" } + [topSet]
        return lines.joined(separator: ", ").replacingOccurrences(of: " · ", with: ", ")
    }
}

/// The records of one exercise on its page.
public enum ExerciseRecords: Sendable, Equatable {
    /// The server could not read them.
    case unreadable
    /// Empty: none yet.
    case lines([RecordLine])

    public static let unreadableText = "Records could not be loaded."

    public init(_ view: ExerciseDetailViewData) {
        guard let records = view.records else {
            self = .unreadable
            return
        }
        self = .lines(
            RecordFormat.exerciseLines(
                records, exerciseId: view.exercise.id, unit: view.unit,
                dateOf: { RecordsContent.date($0, timeZone: view.timezone) }))
    }
}

/// The Records page: the web app's `records/page.tsx`.
public struct RecordsContent: Sendable, Equatable {
    public static let subtitle = "Your best lifts, times and power."
    public static let emptyTitle = "No records yet"
    public static let emptyHint =
        "Log a strength set with a weight, or finish a run, swim or ride, and your bests show here."
    public static let noStrength = "No weighted sets logged yet."

    /// "Garmin workouts count from …"; nil without a Garmin connection.
    public let since: String?
    public let isEmpty: Bool
    public let cardio: [CardioRecordGroup]
    public let strength: [StrengthRecordGroup]
    public let closing: String

    public init(_ view: RecordsViewData) {
        let dateOf = { (instant: Instant) in Self.date(instant, timeZone: view.timezone) }
        since = view.recordsSince.map { "Garmin workouts count from \(dateOf($0))." }
        isEmpty = view.cardio.isEmpty && view.strength.isEmpty
        cardio = RecordFormat.cardioGroups(view.cardio, dateOf: dateOf)
        strength = view.strength.map {
            StrengthRecordGroup(
                id: $0.id, name: $0.name,
                lines: RecordFormat.exerciseLines(
                    $0.bests, exerciseId: $0.id, unit: view.weightUnit, dateOf: dateOf))
        }
        closing =
            "Calculated by adaptiv from your logged sets, results and Garmin recordings. "
            + "These are not Garmin's own records. Dates shown in \(view.timezone)."
    }

    /// The athlete's date of a moment, "Wed, Oct 28, 2026". A dash for an unknown timezone.
    static func date(_ instant: Instant, timeZone: String) -> String {
        DateText.today(in: timeZone, now: instant.date).map { DateText.formatShortDate($0.description) } ?? "—"
    }
}
