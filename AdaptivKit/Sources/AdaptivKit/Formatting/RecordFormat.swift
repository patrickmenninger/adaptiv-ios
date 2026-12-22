import Foundation

/// Where a record line leads.
public enum RecordDestination: Sendable, Equatable {
    case session(UUID)
    case activity(UUID)
}

/// One line of a record list; `note` sits under the value.
public struct RecordLine: Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let meta: String?
    public let value: String
    public let note: String?
    public let destination: RecordDestination?

    public init(
        id: String, title: String, meta: String?, value: String, note: String?,
        destination: RecordDestination? = nil
    ) {
        self.id = id
        self.title = title
        self.meta = meta
        self.value = value
        self.note = note
        self.destination = destination
    }
}

public struct StrengthRecordGroup: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    public let lines: [RecordLine]
}

public struct CardioRecordGroup: Sendable, Equatable, Identifiable {
    /// "run", "swim" or "bike".
    public let id: String
    public let title: String
    public let lines: [RecordLine]
}

/// Port of `domain/records/format.ts`. Records are calculated by Adaptiv. Weights are in the
/// profile's unit; a record distance keeps its own name.
public enum RecordFormat {
    public static func label(_ key: EffortKey) -> String {
        switch key {
        case .run1mi: "1 mile"
        case .run5k: "5K"
        case .run10k: "10K"
        case .runHalf: "Half marathon"
        case .runMarathon: "Marathon"
        case .swim100m: "100 m"
        case .swim200m: "200 m"
        case .swim500m: "500 m"
        case .swim1609m: "1,609 m"
        case .bike20k: "20 km"
        case .bike40k: "40 km"
        case .bikePower5min: "5-minute power"
        case .bikePower20min: "20-minute power"
        }
    }

    public static func label(_ kind: StrengthKind) -> String {
        switch kind {
        case .oneRepMax: "One-rep max"
        case .setVolume: "Best set volume"
        }
    }

    /// Power efforts are watts, the others seconds.
    public static func isPower(_ key: EffortKey) -> Bool {
        key == .bikePower5min || key == .bikePower20min
    }

    private static func sport(_ key: EffortKey) -> String {
        switch key {
        case .run1mi, .run5k, .run10k, .runHalf, .runMarathon: "run"
        case .swim100m, .swim200m, .swim500m, .swim1609m: "swim"
        case .bike20k, .bike40k, .bikePower5min, .bikePower20min: "bike"
        }
    }

    /// "22:41", "1:42:07" or "265 W".
    public static func formatEffort(_ key: EffortKey, _ value: Double) -> String {
        isPower(key) ? "\(JSNumber.string(value)) W" : DurationText.format(seconds: value)
    }

    /// The weight of a single ("225 lb"), or reps x weight of a set ("1,800 lb").
    public static func formatLift(_ kind: ServerValue<StrengthKind>, _ lift: Lift, _ unit: WeightUnit) -> String {
        kind == .known(.setVolume)
            ? UnitFormat.formatVolume(lift.weightKg * Double(lift.reps), unit)
            : UnitFormat.formatWeight(lift.weightKg, unit)
    }

    /// A volume also names its set: "Best set volume · 10 × 180 lb". A kind this build does not know
    /// shows its own name and the set.
    public static func liftDetail(_ kind: ServerValue<StrengthKind>, _ lift: Lift, _ unit: WeightUnit) -> String {
        let name = kind.value.map(label) ?? kind.rawValue
        if kind == .known(.oneRepMax) { return name }
        return "\(name) · \(lift.reps) × \(UnitFormat.formatWeight(lift.weightKg, unit))"
    }

    private static func was(_ previous: String?) -> String {
        previous.map { "was \($0)" } ?? "First result"
    }

    public static func newStrengthLines(
        _ records: [NewStrengthRecord], nameOf: (UUID) -> String, unit: WeightUnit
    ) -> [RecordLine] {
        records.map { record in
            let lift = Lift(weightKg: record.weightKg, reps: record.reps)
            return RecordLine(
                id: "\(record.exerciseId.wire):\(record.kind.rawValue)", title: nameOf(record.exerciseId),
                meta: liftDetail(record.kind, lift, unit), value: formatLift(record.kind, lift, unit),
                note: was(record.previous.map { formatLift(record.kind, $0, unit) }))
        }
    }

    /// An effort this build does not know keeps its key as the name and its bare number.
    public static func newCardioLines(_ records: [NewCardioRecord]) -> [RecordLine] {
        records.map { record in
            func text(_ value: Double) -> String {
                record.key.value.map { formatEffort($0, value) } ?? JSNumber.string(value)
            }
            return RecordLine(
                id: record.key.rawValue, title: record.key.value.map(label) ?? record.key.rawValue,
                meta: nil, value: text(record.value), note: was(record.previous.map(text)))
        }
    }

    /// The current records of one exercise, each opening its workout. `dateOf` gives the athlete's
    /// date of a moment.
    public static func exerciseLines(
        _ bests: [StrengthBest], exerciseId: UUID, unit: WeightUnit, dateOf: (Instant) -> String
    ) -> [RecordLine] {
        StrengthKind.allCases.compactMap { kind in
            guard let best = bests.first(where: { $0.exerciseId == exerciseId && $0.kind == .known(kind) })
            else { return nil }
            let lift = Lift(weightKg: best.weightKg, reps: best.reps)
            return RecordLine(
                id: kind.rawValue, title: label(kind), meta: dateOf(best.startedAt),
                value: formatLift(best.kind, lift, unit),
                note: kind == .setVolume ? "\(best.reps) × \(UnitFormat.formatWeight(best.weightKg, unit))" : nil,
                destination: .session(best.sessionId))
        }
    }

    /// Every exercise with a record, by name. An exercise `names` does not have is left out.
    public static func recordedExercises(
        _ bests: [StrengthBest], names: [UUID: String]
    ) -> [(id: UUID, name: String)] {
        var seen: Set<UUID> = []
        let english = Locale(identifier: "en_US")
        return bests
            .compactMap { best -> (id: UUID, name: String)? in
                guard seen.insert(best.exerciseId).inserted, let name = names[best.exerciseId] else { return nil }
                return (best.exerciseId, name)
            }
            .sorted { $0.name.compare($1.name, options: [], range: nil, locale: english) == .orderedAscending }
    }

    public static func strengthGroups(
        _ bests: [StrengthBest], names: [UUID: String], unit: WeightUnit, dateOf: (Instant) -> String
    ) -> [StrengthRecordGroup] {
        recordedExercises(bests, names: names).map {
            StrengthRecordGroup(
                id: $0.id, name: $0.name,
                lines: exerciseLines(bests, exerciseId: $0.id, unit: unit, dateOf: dateOf))
        }
    }

    /// All 13 efforts under Run, Swim and Bike; "—" without a result. A Garmin activity without a
    /// workout opens itself. An effort this build does not know has no sport and is not listed.
    public static func cardioGroups(
        _ current: [RecordsViewData.Cardio], dateOf: (Instant) -> String
    ) -> [CardioRecordGroup] {
        [("run", "Run"), ("swim", "Swim"), ("bike", "Bike")].map { id, title in
            let lines = EffortKey.allCases.filter { sport($0) == id }.map { key -> RecordLine in
                guard let record = current.last(where: { $0.key == .known(key) }) else {
                    return RecordLine(id: key.rawValue, title: label(key), meta: nil, value: "—", note: nil)
                }
                let destination =
                    record.sessionId.map(RecordDestination.session)
                    ?? record.activityId.map(RecordDestination.activity)
                return RecordLine(
                    id: key.rawValue, title: label(key), meta: dateOf(record.startedAt),
                    value: formatEffort(key, record.value), note: nil, destination: destination)
            }
            return CardioRecordGroup(id: id, title: title, lines: lines)
        }
    }
}
