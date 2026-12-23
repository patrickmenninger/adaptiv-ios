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

    public init(
        sessionId: UUID, blocks: [SessionBlock] = [], plan: [LivePlanBlock] = [], logged: [LoggedSet] = [],
        notes: SessionNotesInput = SessionNotesInput(), exerciseNotes: [UUID: String] = [:],
        deviations: [Deviation] = [], unit: WeightUnit
    ) {
        self.sessionId = sessionId
        self.blocks = blocks
        self.plan = plan
        self.logged = logged
        self.notes = notes
        self.exerciseNotes = exerciseNotes
        self.deviations = deviations
        self.unit = unit
    }

    public init(_ view: LiveStrengthView) {
        self.init(
            sessionId: view.session.id, blocks: view.blocks, plan: view.planBlocks, logged: view.sets,
            notes: SessionNotesInput(view.session), exerciseNotes: view.exerciseNotes, deviations: view.deviations,
            unit: view.units.weight)
    }

    public init(_ view: LiveCardioView) {
        self.init(
            sessionId: view.session.id, notes: SessionNotesInput(view.session), deviations: view.deviations,
            unit: view.units.weight)
    }
}

public struct SessionLog: Sendable, Equatable, Codable {
    public static let version = 1

    public let sessionId: UUID
    /// Set by the store on every write.
    public var savedAt: Instant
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

    public init(
        sessionId: UUID, savedAt: Instant, blocks: [LogBlock] = [], deviations: [LogDeviation] = [],
        notes: SessionNotesInput = SessionNotesInput(), events: [LogEvent] = [], rest: [UUID: Int] = [:],
        steps: [DraftStep]? = nil, restTimer: RestTimer? = nil, lastBlockId: UUID? = nil, startedHere: Bool = false
    ) {
        self.sessionId = sessionId
        self.savedAt = savedAt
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
        return SessionLog(
            sessionId: server.sessionId, savedAt: Instant(logging: now), blocks: Superset.renumbered(blocks),
            deviations: deviations, notes: server.notes, startedHere: startedHere)
    }

    public var removals: Removals { Removals(deviations) }

    // MARK: - Coding

    private enum CodingKeys: String, CodingKey {
        case version = "v"
        case sessionId, savedAt, blocks, deviations, notes, events, rest, steps, restTimer, lastBlockId, startedHere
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
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.version, forKey: .version)
        try values.encode(sessionId, forKey: .sessionId)
        try values.encode(savedAt, forKey: .savedAt)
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
