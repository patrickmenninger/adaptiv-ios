import Foundation

public enum DeviationKind: String, Hashable, Sendable, Codable, CaseIterable {
    case removedExercise = "removed_exercise"
    case removedSet = "removed_set"
    case reducedWeight = "reduced_weight"
    case fewerReps = "fewer_reps"
    case shortenedDuration = "shortened_duration"
    case intensityChange = "intensity_change"
    case substitutedExercise = "substituted_exercise"
    case other
}

/// Where a session differed from its plan.
public struct Deviation: Sendable, Equatable, Identifiable, Decodable {
    public let id: UUID
    public let kind: ServerValue<DeviationKind>
    public let plannedExerciseId: UUID?
    public let plannedSetId: UUID?
    public let plannedCardioStepId: UUID?
    public let reason: String?
    /// Only the documented keys; usually all nil.
    public let details: DeviationDetails
    /// Every key as received, so that a change made elsewhere is sent back with Finish unaltered.
    public let rawDetails: [String: JSONValue]

    private enum CodingKeys: String, CodingKey {
        case id, kind, reason, details
        case plannedExerciseId = "planned_exercise_id"
        case plannedSetId = "planned_set_id"
        case plannedCardioStepId = "planned_cardio_step_id"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        kind = try values.decode(ServerValue<DeviationKind>.self, forKey: .kind)
        plannedExerciseId = try values.decodeIfPresent(UUID.self, forKey: .plannedExerciseId)
        plannedSetId = try values.decodeIfPresent(UUID.self, forKey: .plannedSetId)
        plannedCardioStepId = try values.decodeIfPresent(UUID.self, forKey: .plannedCardioStepId)
        reason = try values.decodeIfPresent(String.self, forKey: .reason)
        details = (try? values.decode(DeviationDetails.self, forKey: .details)) ?? DeviationDetails()
        rawDetails = (try? values.decode([String: JSONValue].self, forKey: .details)) ?? [:]
    }
}

/// `Deviation.details` is open-ended, so decoding never fails: a key that is absent or of another
/// shape is nil, and unknown keys are ignored.
public struct DeviationDetails: Sendable, Equatable, Decodable {
    public enum StepChange: String, Hashable, Sendable {
        case removedStep = "removed_step"
        case editedStep = "edited_step"
        case movedStep = "moved_step"
        case addedStep = "added_step"
    }

    /// The step before the change.
    public struct Step: Sendable, Equatable, Decodable {
        public let stepType: ServerValue<StepType>?
        public let durationS: Double?
        public let distanceM: Double?
        /// Only on `added_step`.
        public let repeatCount: Int?

        private enum CodingKeys: String, CodingKey {
            case stepType = "step_type"
            case durationS = "duration_s"
            case distanceM = "distance_m"
            case repeatCount = "repeat_count"
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            stepType = try? values.decode(ServerValue<StepType>.self, forKey: .stepType)
            durationS = try? values.decode(Double.self, forKey: .durationS)
            distanceM = try? values.decode(Double.self, forKey: .distanceM)
            repeatCount = try? values.decode(Int.self, forKey: .repeatCount)
        }
    }

    /// One side of an edited field, whose type depends on the field's name.
    public enum FieldValue: Sendable, Equatable, Decodable {
        case empty
        case number(Double)
        case text(String)
        case targets([CardioTarget])
        case unreadable

        public init(from decoder: any Decoder) throws {
            guard let value = try? decoder.singleValueContainer() else {
                self = .unreadable
                return
            }
            if value.decodeNil() {
                self = .empty
            } else if let number = try? value.decode(Double.self) {
                self = .number(number)
            } else if let text = try? value.decode(String.self) {
                self = .text(text)
            } else if let targets = try? value.decode([CardioTarget].self) {
                self = .targets(targets)
            } else {
                self = .unreadable
            }
        }
    }

    public struct FieldChange: Sendable, Equatable, Decodable {
        public let from: FieldValue
        public let to: FieldValue

        private enum CodingKeys: String, CodingKey {
            case from, to
        }

        public init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            from = (try? values.decode(FieldValue.self, forKey: .from)) ?? .empty
            to = (try? values.decode(FieldValue.self, forKey: .to)) ?? .empty
        }
    }

    public let replacedByExerciseId: UUID?
    public let replacementBlockId: UUID?
    public let change: ServerValue<StepChange>?
    public let step: Step?
    /// Keys are field names such as `duration_s` or `targets`.
    public let fields: [String: FieldChange]?
    public let fromPosition: Int?
    public let toPosition: Int?

    private enum CodingKeys: String, CodingKey {
        case change, step, fields
        case replacedByExerciseId = "replaced_by_exercise_id"
        case replacementBlockId = "replacement_block_id"
        case fromPosition = "from_position"
        case toPosition = "to_position"
    }

    public init() {
        replacedByExerciseId = nil
        replacementBlockId = nil
        change = nil
        step = nil
        fields = nil
        fromPosition = nil
        toPosition = nil
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        replacedByExerciseId = try? values.decode(UUID.self, forKey: .replacedByExerciseId)
        replacementBlockId = try? values.decode(UUID.self, forKey: .replacementBlockId)
        change = try? values.decode(ServerValue<StepChange>.self, forKey: .change)
        step = try? values.decode(Step.self, forKey: .step)
        fields = try? values.decode([String: FieldChange].self, forKey: .fields)
        fromPosition = try? values.decode(Int.self, forKey: .fromPosition)
        toPosition = try? values.decode(Int.self, forKey: .toPosition)
    }
}
