import Foundation

/// One exercise: its bests over the body it trains, the volume of the last times, and each of them with its sets.
public struct ExercisePage: Sendable, Equatable {
    /// "102.5", "kg", "one rep max".
    public struct Best: Sendable, Equatable, Identifiable {
        public let id: String
        public let value: String
        public let unit: String
        public let label: String
    }

    public struct Time: Sendable, Equatable, Identifiable {
        /// The session.
        public let id: UUID
        /// "Wed 23 Dec".
        public let day: String
        /// "1,588 kg", or "18 reps" of body weight.
        public let total: String
        public let cells: [SetCell]
        /// "2 new records"; nil without any that still stands.
        public let records: String?
        public let isIncomplete: Bool
        public let notes: [String]
        /// The workout it was part of.
        public let workout: String
    }

    public let name: String
    /// "Barbell"; with "archived" for an archived one.
    public let detail: String
    public let bests: [Best]
    public let recordsFailed: Bool
    /// "Chest is the main muscle; triceps and shoulders help."
    public let spokenMuscles: String
    public let graph: ExerciseGraph?
    public let times: [Time]
    public let instructions: String?
    private let main: Set<Muscle>
    private let helping: Set<Muscle>

    /// How many times are shown before "Show all".
    public static let shownTimes = 6

    public init(_ view: ExerciseDetailViewData, now: Date = Date()) {
        let exercise = view.exercise
        name = exercise.name
        detail = [Equipment.label(exercise.equipment), exercise.archived ? "Archived" : nil].compactMap { $0 }
            .joined(separator: ", ")
        instructions = exercise.instructions.flatMap { jsTrim($0).isEmpty ? nil : $0 }
        main = Set((exercise.primaryMuscles ?? []).compactMap(\.value))
        helping = Set((exercise.secondaryMuscles ?? []).compactMap(\.value)).subtracting(main)
        spokenMuscles = Self.spoken(main: main, helping: helping)

        recordsFailed = view.records == nil
        let records = view.records ?? []
        bests = [StrengthKind.oneRepMax, .setVolume].compactMap { kind in
            guard let best = records.first(where: { $0.kind == .known(kind) }) else { return nil }
            let weight = StepItem.split(UnitFormat.formatWeight(best.weightKg, view.unit), label: "")
            let unit = weight.unit ?? ""
            return kind == .oneRepMax
                ? Best(id: kind.rawValue, value: weight.value, unit: unit, label: "one rep max")
                : Best(id: kind.rawValue, value: weight.value, unit: "\(unit) × \(best.reps)", label: "best set")
        }

        let year = DateText.today(in: view.timezone, now: now)?.year
        times = view.history.map { entry in
            let date = DateText.today(in: view.timezone, now: entry.startedAt.date)
            let count = records.filter { $0.sessionId == entry.sessionId }.count
            return Time(
                id: entry.sessionId,
                day: date.map { HomeText.dayMonth($0, withWeekday: true, currentYear: year) } ?? "",
                total: ExerciseGraph.total(entry.sets, view.unit),
                cells: entry.sets.map {
                    SetCell(reps: $0.reps, weightKg: $0.weightKg, rpe: $0.rpe, unit: view.unit, isBodyWeight: true)
                },
                records: count == 0 ? nil : count == 1 ? "New record" : "\(count) new records",
                isIncomplete: entry.status == .known(.incomplete), notes: entry.notes, workout: entry.title)
        }
        graph = ExerciseGraph(view, now: now)
    }

    /// How strongly a muscle is drawn: the main ones full, the helping ones about half, the others faint.
    public func strength(_ muscle: Muscle) -> Double {
        main.contains(muscle) ? 1 : helping.contains(muscle) ? 0.58 : 0.2
    }

    private static func spoken(main: Set<Muscle>, helping: Set<Muscle>) -> String {
        func list(_ muscles: Set<Muscle>) -> String {
            let names = ExerciseSearch.muscles.filter(muscles.contains).map { MuscleSummary.label($0).lowercased() }
            guard let last = names.last, names.count > 1 else { return names.first ?? "" }
            return "\(names.dropLast().joined(separator: ", ")) and \(last)"
        }
        if main.isEmpty { return "Muscles not set." }
        var text = "Main: \(list(main))."
        if !helping.isEmpty { text += " Helping: \(list(helping))." }
        return text
    }
}

/// The volume of the last times as a line, or the repetitions of an exercise that is done without a weight.
public struct ExerciseGraph: Sendable, Equatable {
    public struct Point: Sendable, Equatable, Identifiable {
        public let id: Int
        /// "23 Dec".
        public let day: String
        /// "1,588".
        public let value: String
        /// 0 at the lowest line, 1 at the highest.
        public let height: Double
    }

    public struct Line: Sendable, Equatable, Identifiable {
        public let id: Int
        public let label: String
        public let height: Double
    }

    /// "Volume" or "Reps".
    public let title: String
    /// "last 11 times".
    public let period: String
    /// "kg", "reps".
    public let unit: String
    /// Oldest first; never empty.
    public let points: [Point]
    public let lines: [Line]

    static let shown = 12

    /// Nil when nothing was logged.
    init?(_ view: ExerciseDetailViewData, now: Date) {
        let volumes = view.history.map { Self.volume($0.sets) }
        let isWeighted = volumes.contains { $0 != nil }
        // A time without a weight has no volume, which is not a volume of 0.
        let known = zip(view.history, volumes).compactMap { entry, volume -> (entry: ExerciseDetailViewData.Entry, value: Double)? in
            guard isWeighted else { return (entry, Double(Self.reps(entry.sets))) }
            return volume.map { (entry, view.unit == .lb ? $0 / UnitFormat.kgPerLb : $0) }
        }.prefix(Self.shown).reversed()
        guard !known.isEmpty else { return nil }

        title = isWeighted ? "Volume" : "Reps"
        unit = isWeighted ? view.unit.rawValue : "reps"
        period = known.count == 1 ? "first time" : "last \(known.count) times"
        let values = known.map(\.value)
        let (first, step) = Self.scale(low: values.min() ?? 0, high: values.max() ?? 0)
        let height = { (value: Double) in (value - first) / (2 * step) }
        let year = DateText.today(in: view.timezone, now: now)?.year
        points = known.enumerated().map { index, time in
            let date = DateText.today(in: view.timezone, now: time.entry.startedAt.date)
            return Point(
                id: index, day: date.map { HomeText.dayMonth($0, currentYear: year) } ?? "",
                value: JSNumber.grouped(JSNumber.round(time.value)), height: height(time.value))
        }
        lines = (0...2).map { index in
            let value = first + Double(index) * step
            return Line(id: index, label: JSNumber.grouped(JSNumber.round(value)), height: height(value))
        }
    }

    /// Three lines at round numbers around the values: 1,500, 1,750 and 2,000 for 1,588 to 1,920.
    static func scale(low: Double, high: Double) -> (first: Double, step: Double) {
        // A line of equal values stays flat, not blown up.
        let high = max(high, low * 1.1, low + 2)
        var size = 1.0
        while true {
            for part in [1, 2, 2.5, 5] where (part * size).rounded() == part * size {
                let step = part * size
                let first = (low / step).rounded(.down) * step
                if first + 2 * step >= high { return (first, step) }
            }
            size *= 10
        }
    }

    /// Nil without any weighted set.
    static func volume(_ sets: [PlainSet]) -> Double? {
        let weighted = sets.compactMap { set in set.weightKg.map { $0 * Double(set.reps) } }
        return weighted.isEmpty ? nil : weighted.reduce(0, +)
    }

    static func reps(_ sets: [PlainSet]) -> Int { sets.reduce(0) { $0 + $1.reps } }

    /// "1,588 kg", or "18 reps".
    static func total(_ sets: [PlainSet], _ unit: WeightUnit) -> String {
        if let volume = volume(sets) { return UnitFormat.formatVolume(volume, unit) }
        let reps = reps(sets)
        return "\(reps) \(reps == 1 ? "rep" : "reps")"
    }
}
