import Foundation

/// A workout of a kind this build does not know, so it cannot be read in full or written back.
public struct UnknownWorkoutKind: Error, Equatable {
    public let kind: String
}

// A workout as written (`ScheduledWorkout`, `StrengthTemplate`, `CardioTemplate`, `InputStep` in
// api.md). Every write replaces the whole workout, so a value that is nil is sent as `null`. Row ids
// are sent only when there is one: a row without `id` is new.

public struct InputSet: Sendable, Equatable, Codable {
    public var id: UUID?
    public var targetReps: Int?
    public var targetRepsMax: Int?
    public var targetWeightKg: Double?
    public var targetRpe: Double?

    public init(
        id: UUID? = nil, targetReps: Int? = nil, targetRepsMax: Int? = nil, targetWeightKg: Double? = nil,
        targetRpe: Double? = nil
    ) {
        self.id = id
        self.targetReps = targetReps
        self.targetRepsMax = targetRepsMax
        self.targetWeightKg = targetWeightKg
        self.targetRpe = targetRpe
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case targetReps = "target_reps"
        case targetRepsMax = "target_reps_max"
        case targetWeightKg = "target_weight_kg"
        case targetRpe = "target_rpe"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIDIfPresent(id, forKey: .id)
        try values.encode(targetReps, forKey: .targetReps)
        try values.encode(targetRepsMax, forKey: .targetRepsMax)
        try values.encode(targetWeightKg, forKey: .targetWeightKg)
        try values.encode(targetRpe, forKey: .targetRpe)
    }
}

public struct InputExercise: Sendable, Equatable, Codable {
    public var id: UUID?
    public var exerciseId: UUID
    public var restS: Int?
    public var instructions: String?
    public var sets: [InputSet]

    public init(
        id: UUID? = nil, exerciseId: UUID, restS: Int? = nil, instructions: String? = nil, sets: [InputSet]
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.restS = restS
        self.instructions = instructions
        self.sets = sets
    }

    private enum CodingKeys: String, CodingKey {
        case id, instructions, sets
        case exerciseId = "exercise_id"
        case restS = "rest_s"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIDIfPresent(id, forKey: .id)
        try values.encodeID(exerciseId, forKey: .exerciseId)
        try values.encode(restS, forKey: .restS)
        try values.encode(instructions, forKey: .instructions)
        try values.encode(sets, forKey: .sets)
    }
}

/// A cardio step in the nested form. A `repeat` holds its steps in `children` and has no duration,
/// distance or movement; repeats are not nested.
public struct InputStep: Sendable, Equatable, Codable {
    public var id: UUID?
    public var stepType: ServerValue<StepType>
    /// Sent only for a `repeat`, as is `children`.
    public var repeatCount: Int?
    public var durationS: Int?
    public var distanceM: Double?
    public var targets: [CardioTarget]
    public var notes: String?
    /// A movement, only in "other" workouts.
    public var exerciseId: UUID?
    public var children: [InputStep]

    public init(
        id: UUID? = nil, stepType: ServerValue<StepType>, repeatCount: Int? = nil, durationS: Int? = nil,
        distanceM: Double? = nil, targets: [CardioTarget] = [], notes: String? = nil, exerciseId: UUID? = nil,
        children: [InputStep] = []
    ) {
        self.id = id
        self.stepType = stepType
        self.repeatCount = repeatCount
        self.durationS = durationS
        self.distanceM = distanceM
        self.targets = targets
        self.notes = notes
        self.exerciseId = exerciseId
        self.children = children
    }

    public var isRepeat: Bool { stepType.value == .repeat }

    private enum CodingKeys: String, CodingKey {
        case id, targets, notes, children
        case stepType = "step_type"
        case repeatCount = "repeat_count"
        case durationS = "duration_s"
        case distanceM = "distance_m"
        case exerciseId = "exercise_id"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id)
        stepType = try values.decode(ServerValue<StepType>.self, forKey: .stepType)
        repeatCount = try values.decodeIfPresent(Int.self, forKey: .repeatCount)
        durationS = try values.decodeIfPresent(Int.self, forKey: .durationS)
        distanceM = try values.decodeIfPresent(Double.self, forKey: .distanceM)
        targets = try values.decodeIfPresent([CardioTarget].self, forKey: .targets) ?? []
        notes = try values.decodeIfPresent(String.self, forKey: .notes)
        exerciseId = try values.decodeIfPresent(UUID.self, forKey: .exerciseId)
        children = try values.decodeIfPresent([InputStep].self, forKey: .children) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIDIfPresent(id, forKey: .id)
        try values.encode(stepType, forKey: .stepType)
        try values.encode(targets, forKey: .targets)
        try values.encode(notes, forKey: .notes)
        if isRepeat {
            try values.encode(repeatCount, forKey: .repeatCount)
            try values.encode(children, forKey: .children)
        } else {
            try values.encode(durationS, forKey: .durationS)
            try values.encode(distanceM, forKey: .distanceM)
            try values.encodeID(exerciseId, forKey: .exerciseId)
        }
    }
}

/// A workout without a day: the body of the general workout routes, and the base of `ScheduledWorkout`.
public struct WorkoutDraft: Sendable, Equatable, Codable {
    public enum Content: Sendable, Equatable {
        case strength([InputExercise])
        case cardio(sport: ServerValue<Sport>, steps: [InputStep])
    }

    public var title: String
    public var instructions: String?
    /// For cardio, nil lets the server add up the steps.
    public var plannedDurationS: Int?
    public var content: Content

    public init(title: String, instructions: String? = nil, plannedDurationS: Int? = nil, content: Content) {
        self.title = title
        self.instructions = instructions
        self.plannedDurationS = plannedDurationS
        self.content = content
    }

    private enum CodingKeys: String, CodingKey {
        case kind, title, sport, instructions, exercises, steps
        case plannedDurationS = "planned_duration_s"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        title = try values.decode(String.self, forKey: .title)
        instructions = try values.decodeIfPresent(String.self, forKey: .instructions)
        plannedDurationS = try values.decodeIfPresent(Int.self, forKey: .plannedDurationS)
        switch try values.decode(String.self, forKey: .kind) {
        case WorkoutKind.strength.rawValue:
            content = .strength(try values.decode([InputExercise].self, forKey: .exercises))
        case WorkoutKind.cardio.rawValue:
            content = .cardio(
                sport: try values.decode(ServerValue<Sport>.self, forKey: .sport),
                steps: try values.decode([InputStep].self, forKey: .steps))
        case let other:
            // A kind this build does not know could not be written back.
            throw UnknownWorkoutKind(kind: other)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(title, forKey: .title)
        try values.encode(instructions, forKey: .instructions)
        try values.encode(plannedDurationS, forKey: .plannedDurationS)
        switch content {
        case .strength(let exercises):
            try values.encode(WorkoutKind.strength.rawValue, forKey: .kind)
            try values.encode(exercises, forKey: .exercises)
        case .cardio(let sport, let steps):
            try values.encode(WorkoutKind.cardio.rawValue, forKey: .kind)
            try values.encode(sport, forKey: .sport)
            try values.encode(steps, forKey: .steps)
        }
    }
}

/// A time as it is sent, "HH:MM". Reads give "HH:MM:SS".
public struct InputTime: Sendable, Hashable, Codable, CustomStringConvertible {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// From "HH:MM" or a stored "HH:MM:SS"; the seconds are cut off. Nil for anything else.
    public init?(_ stored: TimeOfDay) {
        var scanner = ASCIIScanner(stored)
        guard let hour = scanner.number(digits: 2), scanner.expect(":"),
            let minute = scanner.number(digits: 2)
        else { return nil }
        if scanner.expect(":") {
            guard let seconds = scanner.number(digits: 2), seconds <= 59 else { return nil }
        }
        guard scanner.isAtEnd else { return nil }
        self.init(hour: hour, minute: minute)
    }

    public var description: String { "\(CivilTime.pad(hour, 2)):\(CivilTime.pad(minute, 2))" }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let value = InputTime(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a time"))
        }
        self = value
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

/// A workout on a day (`ScheduledWorkout` in api.md).
public struct ScheduledWorkout: Sendable, Equatable, Codable {
    public var workout: WorkoutDraft
    public var scheduledDate: CalendarDate
    public var scheduledTime: InputTime?
    public var goalId: UUID?
    public var phaseId: UUID?

    public init(
        workout: WorkoutDraft, scheduledDate: CalendarDate, scheduledTime: InputTime? = nil,
        goalId: UUID? = nil, phaseId: UUID? = nil
    ) {
        self.workout = workout
        self.scheduledDate = scheduledDate
        self.scheduledTime = scheduledTime
        self.goalId = goalId
        self.phaseId = phaseId
    }

    private enum CodingKeys: String, CodingKey {
        case scheduledDate = "scheduled_date"
        case scheduledTime = "scheduled_time"
        case goalId = "goal_id"
        case phaseId = "phase_id"
    }

    public init(from decoder: any Decoder) throws {
        workout = try WorkoutDraft(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        scheduledDate = try values.decode(CalendarDate.self, forKey: .scheduledDate)
        scheduledTime = try values.decodeIfPresent(InputTime.self, forKey: .scheduledTime)
        goalId = try values.decodeIfPresent(UUID.self, forKey: .goalId)
        phaseId = try values.decodeIfPresent(UUID.self, forKey: .phaseId)
    }

    public func encode(to encoder: any Encoder) throws {
        try workout.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(scheduledDate, forKey: .scheduledDate)
        try values.encode(scheduledTime, forKey: .scheduledTime)
        try values.encodeID(goalId, forKey: .goalId)
        try values.encodeID(phaseId, forKey: .phaseId)
    }
}
