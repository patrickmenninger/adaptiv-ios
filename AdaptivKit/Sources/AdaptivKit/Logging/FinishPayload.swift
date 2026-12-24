import Foundation

// Port of `toFinishPayload` (`local-log.ts`) and of `domain/sessions/finish-payload.ts`: the `log` of
// `sessions/:id/finish`, and the check that names what the server would refuse.

/// Reps, weight and RPE are numbers as typed, so that a value that is not one stays visible to the check.
public struct FinishSet: Sendable, Equatable, Encodable {
    public var id: UUID
    public var plannedSetId: UUID?
    public var position: Int
    public var reps: Double
    public var weightKg: Double?
    public var rpe: Double?
    public var completedAt: Instant

    public init(
        id: UUID, plannedSetId: UUID? = nil, position: Int, reps: Double, weightKg: Double? = nil,
        rpe: Double? = nil, completedAt: Instant
    ) {
        self.id = id
        self.plannedSetId = plannedSetId
        self.position = position
        self.reps = reps
        self.weightKg = weightKg
        self.rpe = rpe
        self.completedAt = completedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, position, reps, rpe
        case plannedSetId = "planned_set_id"
        case weightKg = "weight_kg"
        case completedAt = "completed_at"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeID(id, forKey: .id)
        try values.encodeID(plannedSetId, forKey: .plannedSetId)
        try values.encode(position, forKey: .position)
        try values.encode(reps, forKey: .reps)
        try values.encode(weightKg, forKey: .weightKg)
        try values.encode(rpe, forKey: .rpe)
        try values.encode(completedAt, forKey: .completedAt)
    }
}

public struct FinishBlock: Sendable, Equatable, Encodable {
    public var id: UUID
    public var exerciseId: UUID
    public var plannedExerciseId: UUID?
    public var position: Int
    public var supersetId: UUID?
    public var notes: String?
    public var sets: [FinishSet]

    public init(
        id: UUID, exerciseId: UUID, plannedExerciseId: UUID? = nil, position: Int, supersetId: UUID? = nil,
        notes: String? = nil, sets: [FinishSet] = []
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.plannedExerciseId = plannedExerciseId
        self.position = position
        self.supersetId = supersetId
        self.notes = notes
        self.sets = sets
    }

    private enum CodingKeys: String, CodingKey {
        case id, position, notes, sets
        case exerciseId = "exercise_id"
        case plannedExerciseId = "planned_exercise_id"
        case supersetId = "superset_id"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeID(id, forKey: .id)
        try values.encodeID(exerciseId, forKey: .exerciseId)
        try values.encodeID(plannedExerciseId, forKey: .plannedExerciseId)
        try values.encode(position, forKey: .position)
        try values.encodeID(supersetId, forKey: .supersetId)
        try values.encode(notes, forKey: .notes)
        try values.encode(sets, forKey: .sets)
    }
}

public struct FinishDeviation: Sendable, Equatable, Encodable {
    public var id: UUID
    public var kind: DeviationKind
    public var plannedExerciseId: UUID?
    public var plannedSetId: UUID?
    public var plannedCardioStepId: UUID?
    public var reason: String?
    public var details: [String: JSONValue]

    public init(
        id: UUID, kind: DeviationKind, plannedExerciseId: UUID? = nil, plannedSetId: UUID? = nil,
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

    private enum CodingKeys: String, CodingKey {
        case id, kind, reason, details
        case plannedExerciseId = "planned_exercise_id"
        case plannedSetId = "planned_set_id"
        case plannedCardioStepId = "planned_cardio_step_id"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeID(id, forKey: .id)
        try values.encode(kind, forKey: .kind)
        try values.encodeID(plannedExerciseId, forKey: .plannedExerciseId)
        try values.encodeID(plannedSetId, forKey: .plannedSetId)
        try values.encodeID(plannedCardioStepId, forKey: .plannedCardioStepId)
        try values.encode(reason, forKey: .reason)
        try values.encode(details, forKey: .details)
    }
}

/// A flat cardio step as done, after in-workout edits.
public struct FinishStep: Sendable, Equatable, Encodable {
    /// Not always a UUID: an added step has an id made by the app.
    public var id: String
    public var parentStepId: String?
    public var position: Int
    public var stepType: StepType
    public var repeatCount: Int?
    public var durationS: Int?
    public var distanceM: Double?
    public var targets: [CardioTarget]
    public var notes: String?
    public var exerciseId: UUID?

    public init(
        id: String, parentStepId: String? = nil, position: Int, stepType: StepType, repeatCount: Int? = nil,
        durationS: Int? = nil, distanceM: Double? = nil, targets: [CardioTarget] = [], notes: String? = nil,
        exerciseId: UUID? = nil
    ) {
        self.id = id
        self.parentStepId = parentStepId
        self.position = position
        self.stepType = stepType
        self.repeatCount = repeatCount
        self.durationS = durationS
        self.distanceM = distanceM
        self.targets = targets
        self.notes = notes
        self.exerciseId = exerciseId
    }

    private enum CodingKeys: String, CodingKey {
        case id, position, targets, notes
        case parentStepId = "parent_step_id"
        case stepType = "step_type"
        case repeatCount = "repeat_count"
        case durationS = "duration_s"
        case distanceM = "distance_m"
        case exerciseId = "exercise_id"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(parentStepId, forKey: .parentStepId)
        try values.encode(position, forKey: .position)
        try values.encode(stepType.rawValue, forKey: .stepType)
        try values.encode(repeatCount, forKey: .repeatCount)
        try values.encode(durationS, forKey: .durationS)
        try values.encode(distanceM, forKey: .distanceM)
        try values.encode(targets, forKey: .targets)
        try values.encode(notes, forKey: .notes)
        try values.encodeID(exerciseId, forKey: .exerciseId)
    }
}

public struct FinishLog: Sendable, Equatable, Encodable {
    public var blocks: [FinishBlock]
    public var deviations: [FinishDeviation]
    public var notes: SessionNotesInput
    public var events: [LogEvent]
    /// Cardio only; nil, and not sent: done as planned.
    public var steps: [FinishStep]?

    public init(
        blocks: [FinishBlock] = [], deviations: [FinishDeviation] = [], notes: SessionNotesInput = SessionNotesInput(),
        events: [LogEvent] = [], steps: [FinishStep]? = nil
    ) {
        self.blocks = blocks
        self.deviations = deviations
        self.notes = notes
        self.events = events
        self.steps = steps
    }
}

extension SessionLog {
    /// Weights are read in the log's unit. Only logged rows become sets; positions count from 0; blank notes
    /// and reasons are `null`; an untouched loaded weight keeps its exact kg, else the typed value is
    /// converted. Cleared reps are not a number, which the check refuses; the web app sends 0. `steps` are
    /// the session's final step rows, sent only when the log has its own.
    public func finishLog(steps finalSteps: [FinishStep]? = nil) -> FinishLog {
        func text(_ value: String?) -> String? {
            let trimmed = jsTrim(value ?? "")
            return trimmed.isEmpty ? nil : trimmed
        }
        var sentNotes = notes
        sentNotes.notes = text(notes.notes)
        return FinishLog(
            blocks: blocks.enumerated().map { index, block in
                let logged = block.rows.compactMap { row -> (LogRow, UUID, Instant)? in
                    guard let setId = row.setId, let at = row.loggedAt else { return nil }
                    return (row, setId, at)
                }
                return FinishBlock(
                    id: block.id, exerciseId: block.exerciseId, plannedExerciseId: block.plannedExerciseId,
                    position: index, supersetId: block.supersetId, notes: text(block.notes),
                    sets: logged.enumerated().map { position, entry in
                        let (row, setId, at) = entry
                        return FinishSet(
                            id: setId, plannedSetId: row.plannedSetId, position: position,
                            reps: typedNumber(row.reps) ?? .nan,
                            weightKg: row.exactKg ?? typedNumber(row.weight).map { UnitFormat.toKg($0, unit) },
                            rpe: typedNumber(row.rpe), completedAt: at)
                    })
            },
            deviations: deviations.map { change in
                FinishDeviation(
                    id: change.id, kind: change.kind, plannedExerciseId: change.plannedExerciseId,
                    plannedSetId: change.plannedSetId, plannedCardioStepId: change.plannedCardioStepId,
                    reason: text(change.reason), details: change.details)
            },
            notes: sentNotes, events: events, steps: steps == nil ? nil : finalSteps)
    }
}

/// Where the server would refuse a finish log.
public struct FinishProblem: Sendable, Equatable {
    public let path: [IssuePathComponent]
}

public enum FinishCheck {
    public static let blocks = 60
    public static let setsPerBlock = 60
    public static let deviations = 200
    public static let events = 500
    public static let exerciseNote = 1000
    public static let sessionNote = 4000
    public static let steps = 1050
    public static let stepId = 64
    public static let stepNote = 1000

    public static let genericMessage = "Something in this workout can't be saved. Check the sets and try again."

    /// The first problem as a plain sentence: a set's names the exercise and set, anything else is generic.
    public static func describe(
        _ problem: FinishProblem, unit: WeightUnit, names: (Int) -> String? = { _ in nil }
    ) -> String {
        let p = problem.path
        if p.count == 5, p[0] == .key("blocks"), case .index(let block) = p[1], p[2] == .key("sets"),
            case .index(let set) = p[3]
        {
            let what: String? =
                switch p[4] {
                case .key("weight_kg"): "weight must be \(WeightLimit.rangeText(unit))"
                case .key("reps"): "reps must be a whole number from 0 to 1000"
                case .key("rpe"): "RPE must be 1 to 10 in steps of 0.5"
                default: nil
                }
            if let what {
                let name = names(block).flatMap { $0.isEmpty ? nil : $0 } ?? "Exercise \(block + 1)"
                return "\(name), set \(set + 1): \(what)"
            }
        }
        return genericMessage
    }

    /// The message for a log that cannot be sent, or nil.
    public static func message(_ log: FinishLog, unit: WeightUnit, names: (Int) -> String? = { _ in nil }) -> String? {
        problems(log).first.map { describe($0, unit: unit, names: names) }
    }

    public static func problems(_ log: FinishLog) -> [FinishProblem] {
        var found: [FinishProblem] = []
        func add(_ path: [IssuePathComponent]) { found.append(FinishProblem(path: path)) }
        func tooLong(_ text: String?, _ limit: Int) -> Bool { (text?.utf16.count ?? 0) > limit }
        func outside<T: Comparable>(_ value: T?, _ range: ClosedRange<T>) -> Bool {
            value.map { !range.contains($0) } ?? false
        }

        for (i, block) in log.blocks.enumerated() {
            let base: [IssuePathComponent] = [.key("blocks"), .index(i)]
            if outside(block.position, 0...10000) { add(base + [.key("position")]) }
            if tooLong(block.notes, exerciseNote) { add(base + [.key("notes")]) }
            for (j, set) in block.sets.enumerated() {
                let path = base + [.key("sets"), .index(j)]
                if outside(set.position, 0...10000) { add(path + [.key("position")]) }
                if !(set.reps >= 0 && set.reps <= 1000 && set.reps == set.reps.rounded()) {
                    add(path + [.key("reps")])
                }
                if let kg = set.weightKg, !(kg >= 0 && kg <= WeightLimit.maxKg) { add(path + [.key("weight_kg")]) }
                if let rpe = set.rpe, !SetLogger.isValidRPE(rpe) { add(path + [.key("rpe")]) }
            }
            if block.sets.count > setsPerBlock { add(base + [.key("sets")]) }
        }
        if log.blocks.count > blocks { add([.key("blocks")]) }

        for (i, change) in log.deviations.enumerated() where tooLong(change.reason, DeviationRules.maxReason) {
            add([.key("deviations"), .index(i), .key("reason")])
        }
        if log.deviations.count > deviations { add([.key("deviations")]) }

        let notes = log.notes
        if outside(notes.feeling, 1...5) { add([.key("notes"), .key("feeling")]) }
        if outside(notes.fatigue, 1...5) { add([.key("notes"), .key("fatigue")]) }
        if let rpe = notes.perceivedEffortRpe, !SetLogger.isValidRPE(rpe) {
            add([.key("notes"), .key("perceived_effort_rpe")])
        }
        if outside(notes.painLevel, 0...5) { add([.key("notes"), .key("pain_level")]) }
        if tooLong(notes.notes, sessionNote) { add([.key("notes"), .key("notes")]) }
        if log.events.count > events { add([.key("events")]) }

        let rows = log.steps ?? []
        for (i, step) in rows.enumerated() {
            let base: [IssuePathComponent] = [.key("steps"), .index(i)]
            if step.id.isEmpty || step.id.utf16.count > stepId { add(base + [.key("id")]) }
            if let parent = step.parentStepId, parent.isEmpty || parent.utf16.count > stepId {
                add(base + [.key("parent_step_id")])
            }
            if outside(step.position, 0...10000) { add(base + [.key("position")]) }
            if outside(step.repeatCount, 1...100) { add(base + [.key("repeat_count")]) }
            if outside(step.durationS, 1...86400) { add(base + [.key("duration_s")]) }
            if let metres = step.distanceM, !(metres > 0 && metres.isFinite) { add(base + [.key("distance_m")]) }
            if step.targets.count > 6 || PlanTarget.parse(step.targets).count != step.targets.count {
                add(base + [.key("targets")])
            }
            if tooLong(step.notes, stepNote) { add(base + [.key("notes")]) }
        }
        if rows.count > steps { add([.key("steps")]) }

        // The checks across rows are made once every value is in range.
        return found.isEmpty ? crossProblems(log) : found
    }

    private static func crossProblems(_ log: FinishLog) -> [FinishProblem] {
        var found: [FinishProblem] = []
        func add(_ path: [IssuePathComponent]) { found.append(FinishProblem(path: path)) }

        var ids: Set<UUID> = []
        for (i, block) in log.blocks.enumerated() {
            if !ids.insert(block.id).inserted { add([.key("blocks"), .index(i), .key("id")]) }
            for (j, set) in block.sets.enumerated() where !ids.insert(set.id).inserted {
                add([.key("blocks"), .index(i), .key("sets"), .index(j), .key("id")])
            }
        }
        for (i, change) in log.deviations.enumerated() where !ids.insert(change.id).inserted {
            add([.key("deviations"), .index(i), .key("id")])
        }

        let rows = log.steps ?? []
        var stepIds: Set<String> = []
        for (i, step) in rows.enumerated() where !stepIds.insert(step.id).inserted {
            add([.key("steps"), .index(i), .key("id")])
        }
        for (i, step) in rows.enumerated() {
            let base: [IssuePathComponent] = [.key("steps"), .index(i)]
            if step.stepType == .repeat {
                if step.repeatCount == nil { add(base + [.key("repeat_count")]) }
                if step.durationS != nil || step.distanceM != nil { add(base + [.key("duration_s")]) }
                if step.parentStepId != nil { add(base + [.key("parent_step_id")]) }
            } else if step.repeatCount != nil {
                add(base + [.key("repeat_count")])
            }
            if let parentId = step.parentStepId {
                let parent = rows.first { $0.id == parentId }
                if parent?.stepType != .repeat || parent?.parentStepId != nil { add(base + [.key("parent_step_id")]) }
            }
        }

        // A superset is at least two blocks next to each other.
        let order = log.blocks.indices.sorted {
            (log.blocks[$0].position, $0) < (log.blocks[$1].position, $1)
        }
        var groups: [UUID: [(rank: Int, index: Int)]] = [:]
        var seen: [UUID] = []
        for (rank, index) in order.enumerated() {
            guard let superset = log.blocks[index].supersetId else { continue }
            if groups[superset] == nil { seen.append(superset) }
            groups[superset, default: []].append((rank, index))
        }
        for superset in seen {
            guard let group = groups[superset], let first = group.first, let last = group.last else { continue }
            if group.count < 2 || last.rank - first.rank + 1 != group.count {
                add([.key("blocks"), .index(first.index), .key("superset_id")])
            }
        }
        return found
    }
}
