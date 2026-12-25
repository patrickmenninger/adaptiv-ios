import Foundation

// What the strength logger shows of a log (the derived values of the web app's `logger.tsx`).

/// Which exercise is open, which set is next and how the cards are named.
public struct LoggerState: Sendable, Equatable {
    public struct Highlight: Sendable, Equatable {
        public let blockId: UUID
        public let rowKey: UUID
    }

    public let units: [LoggerFocus.Unit]
    public let removed: Removals
    /// The first exercise or superset with an open set.
    public let activeKey: LoggerFocus.UnitKey?
    public let openKey: LoggerFocus.UnitKey?
    /// The next set to do, when its exercise is open.
    public let highlight: Highlight?
    /// "A1", "A2"... by block id.
    public let supersetLabels: [UUID: String]
    private let occurrences: [UUID: Int]
    private let names: [UUID: String]
    private let equipment: [UUID: String]

    public init(_ log: SessionLog, choice: LoggerFocus.OpenChoice? = nil) {
        let removed = log.removals
        let units = LoggerFocus.units(log.blocks)
        let active = LoggerFocus.activeKey(units, removed: removed)
        let open = LoggerFocus.openKey(choice, active: active)
        self.units = units
        self.removed = removed
        activeKey = active
        openKey = open
        supersetLabels = SessionText.supersetLabels(
            log.blocks.map { (key: $0.id, position: $0.position, superset: $0.supersetId) })
        occurrences = SessionBlocks.occurrenceNumbers(log.blocks)
        let used = Set(log.blocks.map(\.exerciseId))
        let exercises = log.exercises.filter { used.contains($0.id) }
        let names = ExerciseNames.distinct(exercises.map { (id: $0.id, name: $0.name, equipment: $0.equipment) })
        self.names = names
        // A name that already tells the equipment does not need it twice.
        equipment = Dictionary(
            exercises.compactMap { item in
                names[item.id] == item.name ? Equipment.label(item.equipment).map { (item.id, $0) } : nil
            }, uniquingKeysWith: { first, _ in first })
        highlight = Self.highlight(log, unit: units.first { $0.key == open }, removed: removed)
    }

    private static func highlight(_ log: SessionLog, unit: LoggerFocus.Unit?, removed: Removals) -> Highlight? {
        guard let unit else { return nil }
        if let next = Superset.nextInRound(log.blocks, justLogged: log.lastBlockId, removed: removed),
            unit.blocks.contains(where: { $0.id == next.block.id })
        {
            return Highlight(blockId: next.block.id, rowKey: next.row.key)
        }
        for block in unit.blocks {
            if let row = NextSet.openRows(block, removed: removed).first {
                return Highlight(blockId: block.id, rowKey: row.key)
            }
        }
        return nil
    }

    /// Whether the unit's cards are shown: the open one, one with every exercise removed, and one an
    /// inline form is about.
    public func isOpen(_ unit: LoggerFocus.Unit, concerning blockId: UUID? = nil) -> Bool {
        unit.key == openKey || unit.blocks.allSatisfy { removed.isRemoved($0) }
            || unit.blocks.contains { $0.id == blockId }
    }

    /// "Bench Press", or "Bench Press · 2" for the second card of an exercise.
    public func name(of block: LogBlock) -> String {
        SessionBlocks.label(names[block.exerciseId] ?? "Unknown exercise", occurrence: occurrences[block.id] ?? 1)
    }

    /// "Barbell"; nil when it is not known, or part of the name.
    public func equipment(of block: LogBlock) -> String? { equipment[block.exerciseId] }

    /// "Superset A · Round 2 of 3" for an open group, "Superset A · Done" or "… · Opens together" else.
    public func supersetTitle(_ unit: LoggerFocus.Unit, isOpen: Bool) -> String {
        let letter = unit.blocks.first.flatMap { supersetLabels[$0.id] }.map(SessionText.supersetLetter) ?? ""
        let title = letter.isEmpty ? "Superset" : "Superset \(letter)"
        if isOpen {
            guard let round = LoggerFocus.supersetRound(unit.blocks, removed: removed) else { return title }
            return "\(title) · Round \(round.round) of \(round.rounds)"
        }
        return "\(title) · \(LoggerFocus.isDone(unit, removed: removed) ? "Done" : "Opens together")"
    }
}

/// The texts of the logger.
public enum LoggerText {
    public static let finishPrompt = "Finish this workout? You will not be able to log more sets."
    /// The session was started elsewhere and this device has not seen what was logged there.
    public static let startedElsewhere =
        "This workout was not started on this phone. Sets logged for it elsewhere may exist only there, "
        + "and finishing here saves only what is logged on this phone."
    public static let notSaved =
        "Could not save on this phone. What you changed is kept only while the app stays open."
    public static let offline =
        "The latest from the server could not be loaded. You can keep logging: it is saved on this phone."

    public static func unreadable(_ reason: SessionLogStore.Unreadable) -> String {
        let why =
            reason == .otherVersion
            ? "was written by another version of the app" : "could not be read"
        return "The saved log of this workout \(why). It was set aside, not deleted. "
            + "A new log starts from what the server has."
    }

    public static func title(_ info: LogSessionInfo?) -> String {
        info?.title ?? "Unplanned workout"
    }

    /// "Wednesday 23 December, 6:10 AM"; nil for a timezone this device does not know.
    public static func date(_ log: SessionLog) -> String? {
        guard let info = log.info, let zone = info.timezone,
            let day = DateText.today(in: zone, now: info.startedAt.date),
            let time = TimeFormat.formatInstantTime12(info.startedAt.date, timeZone: zone)
        else { return nil }
        return "\(HomeText.fullDate(day)), \(time)"
    }

    /// "1 / 3": exercises done of those not removed.
    public static func exercises(_ stats: SessionStats) -> String {
        "\(stats.done) / \(stats.total)"
    }

    /// The total volume; "BW" when only unweighted sets are logged, "—" with none.
    public static func volume(_ stats: SessionStats, unit: WeightUnit) -> String {
        if let kg = stats.volumeKg { return UnitFormat.formatVolume(kg, unit) }
        return stats.logged > 0 ? SessionText.bodyweight : SessionText.missing
    }

    private static func loggedSets(_ count: Int) -> String {
        "\(count) logged set\(count == 1 ? "" : "s")"
    }

    public static func removeQuestion(_ name: String, loggedSets: Int) -> String {
        "Remove \(name) and its \(Self.loggedSets(loggedSets))?"
    }

    public static func undoReplaceQuestion(_ replacement: String, loggedSets: Int) -> String {
        "Undo the replace? \(replacement) and its \(Self.loggedSets(loggedSets)) will be removed."
    }

    /// The line under a removed or replaced exercise: "Replaced with Leg Press — Knee · 2 logged".
    public static func removedStatus(replacement: String?, reason: String?, loggedSets: Int) -> String {
        var text = replacement.map { "Replaced with \($0)" } ?? "Removed"
        if let reason = reason.map(jsTrim), !reason.isEmpty { text += " — \(reason)" }
        if loggedSets > 0 { text += " · \(loggedSets) logged" }
        return text
    }

    /// A number as the web app writes it: "7.5", "8".
    public static func number(_ value: Double) -> String {
        JSNumber.string(value)
    }

    /// "Target: 5 reps @ 100 kg · RPE 8"; nil when the plan says nothing about the set.
    public static func target(_ set: LivePlanBlock.PlanSet, unit: WeightUnit) -> String? {
        guard set.reps != nil || set.weightKg != nil || set.rpe != nil else { return nil }
        return "Target: "
            + SessionText.setSummary(
                reps: set.reps, repsMax: nil, weightKg: set.weightKg, rpe: set.rpe, unit: unit)
    }
}

extension SessionLog {
    /// The totals of the header.
    public var stats: SessionStats {
        SessionStats(blocks, removed: removals, unit: unit)
    }

    private var serverStatus: SessionStatus {
        info?.isPaused == true ? .paused : .inProgress
    }

    public var isPaused: Bool {
        isPaused(serverStatus: serverStatus)
    }

    public mutating func togglePause(now: Date) {
        if isPaused {
            resume(now: now, serverStatus: serverStatus)
        } else {
            pause(now: now, serverStatus: serverStatus)
        }
    }

    /// The active time so far, paused time left out.
    public func elapsedSeconds(now: Date) -> Int {
        let server = info?.events.map { SessionClockEvent(event: $0.event, at: $0.at.date) } ?? []
        let local = events.map { SessionClockEvent(event: $0.event.rawValue, at: $0.at.date) }
        return SessionClock.activeSeconds(server + local, now: now)
    }
}
