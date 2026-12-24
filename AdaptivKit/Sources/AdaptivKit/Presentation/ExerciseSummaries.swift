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

/// The sports of the Records page, one pill each.
public enum RecordSport: String, Sendable, Hashable, CaseIterable {
    case lifting, run, bike, swim

    public var title: String { rawValue.capitalized }
}

/// One record: its value, its date and where it leads.
public struct RecordCell: Sendable, Equatable {
    public let value: String
    public let date: String
    public let destination: RecordDestination?
}

/// An exercise's two records; nil where there is none yet.
public struct LiftRecord: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    public let oneRep: RecordCell?
    public let bestSet: RecordCell?
}

/// One effort of a run, ride or swim; no record yet without a cell.
public struct CardioRecord: Sendable, Equatable, Identifiable {
    /// The effort's key, "run_5k".
    public let id: String
    public let title: String
    public let record: RecordCell?
}

/// The Records page: the web app's `records/page.tsx`.
public struct RecordsContent: Sendable, Equatable {
    public static let subtitle = "Your best lifts, times and power"
    public static let emptyTitle = "No records yet"
    public static let emptyHint =
        "Log a strength set with a weight, or finish a run, swim or ride, and your bests show here."
    public static let noStrength = "No weighted sets logged yet."
    public static let noRecord = "None yet"
    public static let oneRep = "One rep"
    public static let bestSet = "Best set"
    public static let closing =
        "Worked out by Adaptiv from your sets and Garmin recordings. These are not Garmin's own records."

    /// "Garmin workouts count from …"; nil without a Garmin connection.
    public let since: String?
    public let isEmpty: Bool
    public let lifting: [LiftRecord]
    private let cardio: [String: [CardioRecord]]

    public init(_ view: RecordsViewData, now: Date = Date()) {
        let zone = view.timezone
        let dateOf = { (instant: Instant) in Self.brief(instant, timeZone: zone, now: now) }
        since = view.recordsSince.map { "Garmin workouts count from \(Self.date($0, timeZone: zone))." }
        isEmpty = view.cardio.isEmpty && view.strength.isEmpty
        lifting = view.strength.map { exercise in
            func cell(_ kind: StrengthKind) -> RecordCell? {
                guard let best = exercise.bests.first(where: { $0.kind == .known(kind) }) else { return nil }
                let weight = UnitFormat.formatWeight(best.weightKg, view.weightUnit)
                return RecordCell(
                    value: kind == .oneRepMax ? weight : "\(weight) × \(best.reps)",
                    date: dateOf(best.startedAt), destination: .session(best.sessionId))
            }
            return LiftRecord(id: exercise.id, name: exercise.name, oneRep: cell(.oneRepMax), bestSet: cell(.setVolume))
        }
        cardio = Dictionary(
            uniqueKeysWithValues: RecordFormat.cardioGroups(view.cardio, dateOf: dateOf).map { group in
                (
                    group.id,
                    group.lines.map { line in
                        CardioRecord(
                            id: line.id, title: line.title,
                            record: line.meta.map {
                                RecordCell(value: line.value, date: $0, destination: line.destination)
                            })
                    }
                )
            })
    }

    /// The efforts of one sport; empty for lifting.
    public func cardio(_ sport: RecordSport) -> [CardioRecord] { cardio[sport.rawValue] ?? [] }

    /// "8 Oct", with the year when it is not this one. A dash for an unknown timezone.
    static func brief(_ instant: Instant, timeZone: String, now: Date) -> String {
        guard let day = DateText.today(in: timeZone, now: instant.date) else { return "—" }
        let full = DateText.formatCalendarDate(day.description)
        guard let today = DateText.today(in: timeZone, now: now), today.year == day.year else { return full }
        return full.split(separator: " ").dropLast().joined(separator: " ")
    }

    /// The athlete's date of a moment, "Wed, Oct 28, 2026". A dash for an unknown timezone.
    static func date(_ instant: Instant, timeZone: String) -> String {
        DateText.today(in: timeZone, now: instant.date).map { DateText.formatShortDate($0.description) } ?? "—"
    }
}
