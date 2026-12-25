import Foundation

// Port of `domain/sessions/local-log.ts`: everything a running session records on this device between
// Start and Finish. It is sent once, with Finish or End early. The updates are in SessionLogUpdates.swift
// and the finish payload in FinishPayload.swift.
//
// Kept until the session is finished or discarded: the web app's 48-hour expiry is not ported.

public struct LogDeviation: Sendable, Equatable, Identifiable, Codable {
    public var id: UUID
    public var kind: DeviationKind
    public var plannedExerciseId: UUID?
    public var plannedSetId: UUID?
    public var plannedCardioStepId: UUID?
    public var reason: String?
    public var details: [String: JSONValue]

    public init(
        id: UUID = UUID(), kind: DeviationKind, plannedExerciseId: UUID? = nil, plannedSetId: UUID? = nil,
        plannedCardioStepId: UUID? = nil, reason: String? = nil, details: [String: JSONValue] = [:]
    ) {
        self.id = id
        self.kind = kind
        self.plannedExerciseId = plannedExerciseId
        self.plannedSetId = plannedSetId
        self.plannedCardioStepId = plannedCardioStepId
        self.reason = reason
        self.details = details
    }
}

/// A pause or resume recorded here, after the server's own events.
public struct LogEvent: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable {
        case pause, resume
    }

    public var event: Kind
    public var at: Instant

    public init(event: Kind, at: Instant) {
        self.event = event
        self.at = at
    }
}

/// The name and library rest of an exercise in the log, so that a set can be logged without the server.
public struct LogExercise: Sendable, Equatable, Identifiable, Codable {
    public var id: UUID
    public var name: String
    public var defaultRestS: Int?
    /// Nil in a log from an older version, too.
    public var equipment: String?

    public init(id: UUID, name: String, defaultRestS: Int? = nil, equipment: String? = nil) {
        self.id = id
        self.name = name
        self.defaultRestS = defaultRestS
        self.equipment = equipment
    }

    public init(_ exercise: PickerExercise) {
        self.init(id: exercise.id, name: exercise.name, defaultRestS: exercise.defaultRestS, equipment: exercise.equipment)
    }
}

/// What the logger's header needs of the session, as the server last said it.
public struct LogSessionInfo: Sendable, Equatable, Codable {
    public struct Event: Sendable, Equatable, Codable {
        public var event: String
        public var at: Instant

        public init(event: String, at: Instant) {
            self.event = event
            self.at = at
        }
    }

    public var isStrength: Bool
    /// The profile's timezone, in which the start is dated.
    public var timezone: String?
    /// The plan's title; nil without a plan.
    public var title: String?
    public var startedAt: Instant
    public var isPaused: Bool
    /// The server's own start, pause and resume.
    public var events: [Event]

    public init(
        isStrength: Bool, timezone: String? = nil, title: String? = nil, startedAt: Instant,
        isPaused: Bool = false, events: [Event] = []
    ) {
        self.isStrength = isStrength
        self.timezone = timezone
        self.title = title
        self.startedAt = startedAt
        self.isPaused = isPaused
        self.events = events
    }

    init(isStrength: Bool, timezone: String, title: String?, session: SessionInfo, events: [SessionEvent]) {
        self.init(
            isStrength: isStrength, timezone: timezone, title: title, startedAt: session.startedAt,
            isPaused: session.status.value == .paused,
            events: events.map { Event(event: $0.event.rawValue, at: $0.at) })
    }
}

/// What the live view holds of the server's state: the starting point of a log.
public struct ServerLogState: Sendable, Equatable {
    public var sessionId: UUID
    public var blocks: [SessionBlock]
    public var plan: [LivePlanBlock]
    public var logged: [LoggedSet]
    public var notes: SessionNotesInput
    /// Prefill for blocks without a note, by exercise.
    public var exerciseNotes: [UUID: String]
    public var deviations: [Deviation]
    public var unit: WeightUnit
    public var exercises: [LogExercise]
    public var info: LogSessionInfo?
    public var cardio: CardioLogPlan?

    public init(
        sessionId: UUID, blocks: [SessionBlock] = [], plan: [LivePlanBlock] = [], logged: [LoggedSet] = [],
        notes: SessionNotesInput = SessionNotesInput(), exerciseNotes: [UUID: String] = [:],
        deviations: [Deviation] = [], unit: WeightUnit, exercises: [LogExercise] = [], info: LogSessionInfo? = nil,
        cardio: CardioLogPlan? = nil
    ) {
        self.sessionId = sessionId
        self.blocks = blocks
        self.plan = plan
        self.logged = logged
        self.notes = notes
        self.exerciseNotes = exerciseNotes
        self.deviations = deviations
        self.unit = unit
        self.exercises = exercises
        self.info = info
        self.cardio = cardio
    }

    public init(_ view: LiveStrengthView) {
        self.init(
            sessionId: view.session.id, blocks: view.blocks, plan: view.planBlocks, logged: view.sets,
            notes: SessionNotesInput(view.session), exerciseNotes: view.exerciseNotes, deviations: view.deviations,
            unit: view.units.weight, exercises: view.library.map(LogExercise.init),
            info: LogSessionInfo(
                isStrength: true, timezone: view.timezone, title: view.plan?.title, session: view.session, events: view.events))
    }

    public init(_ view: LiveCardioView) {
        self.init(
            sessionId: view.session.id, notes: SessionNotesInput(view.session), deviations: view.deviations,
            unit: view.units.weight,
            info: LogSessionInfo(
                isStrength: false, timezone: view.timezone, title: view.plan?.title, session: view.session, events: view.events),
            cardio: CardioLogPlan(view))
    }
}

public struct SessionLog: Sendable, Equatable, Codable {
    public static let version = 1

    public let sessionId: UUID
    /// Set by the store on every write.
    public var savedAt: Instant
    /// The unit the weights were typed in. It stays when the profile's unit changes during the workout.
    public let unit: WeightUnit
    /// The exercises of the blocks.
    public var exercises: [LogExercise]
    public var info: LogSessionInfo?
    /// Empty for cardio.
    public var blocks: [LogBlock]
    public var deviations: [LogDeviation]
    public var notes: SessionNotesInput
    public var events: [LogEvent]
    /// Rest overrides by block id, in seconds; 0 is off.
    public var rest: [UUID: Int]
    /// Cardio only: the session's own copy of the steps after editing them; nil: as planned.
    public var steps: [DraftStep]?
    public var restTimer: RestTimer?
    /// The block a set was last logged in; it stays current while it has sets left.
    public var lastBlockId: UUID?
    /// This device started the session, so no other device holds sets the app does not know of.
    public var startedHere: Bool
    /// Cardio only: the plan, so that the steps can be followed without the server.
    public var cardio: CardioLogPlan?
    /// Cardio only: the step being done; nil before the first was started.
    public var tracker: StepTracker?
    /// Cardio only: the pool lengths of a swim.
    public var swim: SwimCounter?
    /// Cardio only: typed results that have not been saved.
    public var resultsDraft: CardioResultsForm?
    /// Edited steps were stored and cannot be read. Finish says so instead of sending the plan's steps.
    public var stepsUnreadable = false
    /// The server has the session as finished; the log is only kept until it is seen to be saved.
    public var isOver = false
    /// A Live Activity was started for this workout, so that one the athlete swiped away stays away.
    public var hasStartedActivity = false
    /// The plan's targets as the logger writes them, by planned set, for a set whose values were cleared.
    public var targets: [UUID: String] = [:]

    public init(
        sessionId: UUID, savedAt: Instant, unit: WeightUnit = .kg, exercises: [LogExercise] = [],
        info: LogSessionInfo? = nil, blocks: [LogBlock] = [], deviations: [LogDeviation] = [],
        notes: SessionNotesInput = SessionNotesInput(), events: [LogEvent] = [], rest: [UUID: Int] = [:],
        steps: [DraftStep]? = nil, restTimer: RestTimer? = nil, lastBlockId: UUID? = nil, startedHere: Bool = false
    ) {
        self.sessionId = sessionId
        self.savedAt = savedAt
        self.unit = unit
        self.exercises = exercises
        self.info = info
        self.blocks = blocks
        self.deviations = deviations
        self.notes = notes
        self.events = events
        self.rest = rest
        self.steps = steps
        self.restTimer = restTimer
        self.lastBlockId = lastBlockId
        self.startedHere = startedHere
    }

    /// The log for a session with nothing stored on this device: the server state as it is. A change
    /// of a kind this build does not know is left out, as the web app does.
    public static func initial(_ server: ServerLogState, startedHere: Bool = false, now: Date) -> SessionLog {
        var blocks = SessionBlocks.build(server.blocks, plan: server.plan, logged: server.logged, unit: server.unit)
        for index in blocks.indices where blocks[index].notes.isEmpty {
            blocks[index].notes = server.exerciseNotes[blocks[index].exerciseId] ?? ""
        }
        let deviations = server.deviations.compactMap { change -> LogDeviation? in
            guard let kind = change.kind.value else { return nil }
            return LogDeviation(
                id: change.id, kind: kind, plannedExerciseId: change.plannedExerciseId,
                plannedSetId: change.plannedSetId, plannedCardioStepId: change.plannedCardioStepId,
                reason: change.reason, details: change.rawDetails)
        }
        let used = Set(blocks.map(\.exerciseId))
        var log = SessionLog(
            sessionId: server.sessionId, savedAt: Instant(logging: now), unit: server.unit,
            exercises: server.exercises.filter { used.contains($0.id) }, info: server.info,
            blocks: Superset.renumbered(blocks), deviations: deviations, notes: server.notes, startedHere: startedHere)
        log.cardio = server.cardio
        log.targets = targetTexts(server.plan, unit: server.unit)
        return log
    }

    private static func targetTexts(_ plan: [LivePlanBlock], unit: WeightUnit) -> [UUID: String] {
        Dictionary(
            plan.flatMap(\.sets).compactMap { set in
                LoggerText.target(set, unit: unit).map { (set.plannedSetId, $0) }
            }, uniquingKeysWith: { first, _ in first })
    }

    public var removals: Removals { Removals(deviations) }

    public func exercise(_ id: UUID) -> LogExercise? {
        exercises.first { $0.id == id }
    }

    /// Keeps what a set of these exercises needs; known ones are renamed.
    public mutating func remember(_ added: [LogExercise]) {
        for exercise in added {
            if let index = exercises.firstIndex(where: { $0.id == exercise.id }) {
                exercises[index] = exercise
            } else {
                exercises.append(exercise)
            }
        }
    }

    /// Takes the names, rest defaults and clock of a freshly loaded live view. What was logged, and the
    /// unit it was typed in, stay.
    public mutating func refresh(from view: LiveStrengthView) {
        guard view.session.id == sessionId else { return }
        let used = Set(blocks.map(\.exerciseId))
        remember(view.library.filter { used.contains($0.id) }.map(LogExercise.init))
        info = ServerLogState(view).info
        targets = Self.targetTexts(view.planBlocks, unit: unit)
    }

    // MARK: - Coding

    private enum CodingKeys: String, CodingKey {
        case version = "v"
        case sessionId, savedAt, unit, exercises, info, blocks, deviations, notes, events, rest, steps, restTimer, lastBlockId, startedHere
        case cardio, tracker, swim, resultsDraft, stepsUnreadable, isOver, hasStartedActivity, targets
    }

    /// Rest overrides, edited steps and the timer that cannot be read are dropped and the rest kept.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard try values.decode(Int.self, forKey: .version) == Self.version else {
            throw DecodingError.dataCorruptedError(
                forKey: .version, in: values, debugDescription: "Another version")
        }
        sessionId = try values.decode(UUID.self, forKey: .sessionId)
        savedAt = try values.decode(Instant.self, forKey: .savedAt)
        unit = try values.decode(WeightUnit.self, forKey: .unit)
        exercises = try values.decode([LogExercise].self, forKey: .exercises)
        info = try? values.decode(LogSessionInfo.self, forKey: .info)
        blocks = try values.decode([LogBlock].self, forKey: .blocks)
        deviations = try values.decode([LogDeviation].self, forKey: .deviations)
        notes = try values.decode(SessionNotesInput.self, forKey: .notes)
        events = try values.decode([LogEvent].self, forKey: .events)
        let stored = (try? values.decode(JSONValue.self, forKey: .rest)).flatMap(Rest.sanitizeOverrides) ?? [:]
        rest = Dictionary(
            stored.compactMap { key, seconds in UUID(uuidString: key).map { ($0, seconds) } },
            uniquingKeysWith: { first, _ in first })
        steps = try? values.decode([DraftStep].self, forKey: .steps)
        restTimer = try? values.decode(RestTimer.self, forKey: .restTimer)
        lastBlockId = try? values.decode(UUID.self, forKey: .lastBlockId)
        startedHere = (try? values.decode(Bool.self, forKey: .startedHere)) ?? false
        cardio = try? values.decode(CardioLogPlan.self, forKey: .cardio)
        tracker = try? values.decode(StepTracker.self, forKey: .tracker)
        swim = try? values.decode(SwimCounter.self, forKey: .swim)
        resultsDraft = try? values.decode(CardioResultsForm.self, forKey: .resultsDraft)
        stepsUnreadable =
            (steps == nil && values.contains(.steps))
            || (try? values.decode(Bool.self, forKey: .stepsUnreadable)) == true
        isOver = (try? values.decode(Bool.self, forKey: .isOver)) ?? false
        hasStartedActivity = (try? values.decode(Bool.self, forKey: .hasStartedActivity)) ?? false
        let texts = (try? values.decode([String: String].self, forKey: .targets)) ?? [:]
        targets = Dictionary(
            texts.compactMap { key, text in UUID(uuidString: key).map { ($0, text) } },
            uniquingKeysWith: { first, _ in first })
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.version, forKey: .version)
        try values.encode(sessionId, forKey: .sessionId)
        try values.encode(savedAt, forKey: .savedAt)
        try values.encode(unit, forKey: .unit)
        try values.encode(exercises, forKey: .exercises)
        try values.encodeIfPresent(info, forKey: .info)
        try values.encode(blocks, forKey: .blocks)
        try values.encode(deviations, forKey: .deviations)
        try values.encode(notes, forKey: .notes)
        try values.encode(events, forKey: .events)
        try values.encode(
            Dictionary(uniqueKeysWithValues: rest.map { ($0.key.wire, $0.value) }), forKey: .rest)
        try values.encodeIfPresent(steps, forKey: .steps)
        try values.encodeIfPresent(restTimer, forKey: .restTimer)
        try values.encodeIfPresent(lastBlockId, forKey: .lastBlockId)
        try values.encode(startedHere, forKey: .startedHere)
        try values.encodeIfPresent(cardio, forKey: .cardio)
        try values.encodeIfPresent(tracker, forKey: .tracker)
        try values.encodeIfPresent(swim, forKey: .swim)
        try values.encodeIfPresent(resultsDraft, forKey: .resultsDraft)
        if stepsUnreadable { try values.encode(true, forKey: .stepsUnreadable) }
        if isOver { try values.encode(true, forKey: .isOver) }
        if hasStartedActivity { try values.encode(true, forKey: .hasStartedActivity) }
        if !targets.isEmpty {
            try values.encode(
                Dictionary(uniqueKeysWithValues: targets.map { ($0.key.wire, $0.value) }), forKey: .targets)
        }
    }
}

extension Instant {
    /// A moment as the log records it: whole milliseconds, so that it reads back from a file unchanged.
    public init(logging date: Date) {
        let milliseconds = Int64((date.timeIntervalSince1970 * 1000).rounded(.down))
        var seconds = milliseconds / 1000
        var rest = milliseconds % 1000
        if rest < 0 {
            rest += 1000
            seconds -= 1
        }
        self.init(Date(timeIntervalSince1970: Double(seconds) + Double(rest * 1000) / 1_000_000))
    }
}
