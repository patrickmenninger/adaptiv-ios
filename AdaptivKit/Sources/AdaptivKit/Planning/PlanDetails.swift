import Foundation

// What both workout builders (strength here, cardio later) and the general workouts share: the
// workout types, the fields around the content, typed numbers and the problems a save can have.

/// What "New workout" offers, in display order (`domain/plan/adhoc.ts`). All but `strength` are
/// cardio sports.
public enum PlanType: String, Sendable, Hashable, CaseIterable {
    case strength, run, bike, swim, other

    public var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// A typed number: the TypeScript `number | string | null` of the web builders.
public enum PlanNumber: Sendable, Equatable {
    /// Nothing was typed.
    case none
    case number(Double)
    /// Not a number; refused when saving.
    case raw(String)

    /// As JavaScript's `Number(text.trim())`, which the web builders use.
    public static func parse(_ text: String) -> PlanNumber {
        let trimmed = jsTrim(text)
        if trimmed.isEmpty { return .none }
        for (prefix, radix) in [("0x", 16), ("0o", 8), ("0b", 2)] where trimmed.lowercased().hasPrefix(prefix) {
            return UInt64(trimmed.dropFirst(2), radix: radix).map { .number(Double($0)) } ?? .raw(trimmed)
        }
        // `Double` also reads "nan", "inf" and hexadecimal floats, which JavaScript does not.
        let decimal = trimmed.utf8.allSatisfy { (48...57).contains($0) || "+-.eE".utf8.contains($0) }
        guard decimal, let value = Double(trimmed), value.isFinite else { return .raw(trimmed) }
        return .number(value)
    }

    var value: Double? {
        if case .number(let value) = self { value } else { nil }
    }
}

/// A stored value and the text it was loaded as. While the text is unchanged the stored value is sent
/// back, so that rounding for display never edits a plan.
public struct LoadedValue: Sendable, Equatable, Codable {
    public let display: String
    public let stored: Double

    public init(display: String, stored: Double) {
        self.display = display
        self.stored = stored
    }
}

/// The fields around a workout's content, as typed.
public struct PlanDetails: Sendable, Equatable {
    public static let titleLimit = 120
    public static let instructionsLimit = 4000
    public static let reasonLimit = 500

    public var title: String
    public var date: CalendarDate
    /// "HH:MM", or "" for none.
    public var time: String
    public var goalId: UUID?
    /// Phase of the goal (coach plans). Not editable; carried so that an edit keeps it.
    public var phaseId: UUID?
    public var durationMinutes: String
    public var instructions: String
    public var loadedDuration: LoadedValue?

    public init(
        title: String, date: CalendarDate, time: String = "", goalId: UUID? = nil, phaseId: UUID? = nil,
        durationMinutes: String = "", instructions: String = "", loadedDuration: LoadedValue? = nil
    ) {
        self.title = title
        self.date = date
        self.time = time
        self.goalId = goalId
        self.phaseId = phaseId
        self.durationMinutes = durationMinutes
        self.instructions = instructions
        self.loadedDuration = loadedDuration
    }

    public init(_ plan: WorkoutPlan) {
        let minutes = plan.plannedDurationS.map { JSNumber.string(JSNumber.round(Double($0) / 60 * 10) / 10) }
        self.init(
            title: plan.title, date: plan.scheduledDate,
            time: plan.scheduledTime.flatMap { InputTime($0)?.description } ?? "",
            goalId: plan.goalId, phaseId: plan.phaseId, durationMinutes: minutes ?? "",
            instructions: plan.instructions ?? "",
            loadedDuration: plan.plannedDurationS.flatMap { seconds in
                minutes.map { LoadedValue(display: $0, stored: Double(seconds)) }
            })
    }

    /// Another goal has other phases, so the phase is dropped.
    public mutating func setGoal(_ id: UUID?) {
        guard id != goalId else { return }
        goalId = id
        phaseId = nil
    }

    var durationSeconds: PlanNumber {
        if let loadedDuration, loadedDuration.display == jsTrim(durationMinutes) {
            return .number(loadedDuration.stored)
        }
        let minutes = PlanNumber.parse(durationMinutes)
        if case .number(let value) = minutes { return .number(JSNumber.round(value * 60)) }
        return minutes
    }

    /// Text as it is sent: nil when blank.
    static func text(_ value: String) -> String? {
        jsTrim(value).isEmpty ? nil : value
    }
}

/// Why a workout cannot be saved, in the web app's words.
public struct PlanProblems: Error, Sendable, Equatable {
    public static let heading = "Please fix the following:"

    public var lines: [String]
    public var title: String?
    public var instructions: String?

    public init(lines: [String] = [], title: String? = nil, instructions: String? = nil) {
        self.lines = lines
        self.title = title
        self.instructions = instructions
    }

    public var isEmpty: Bool { lines.isEmpty }

    mutating func add(_ line: String) {
        if !lines.contains(line) { lines.append(line) }
    }
}

extension PlanDetails {
    /// What a text field holds after typing, as a web input with `maxlength`: typing cannot pass the
    /// limit, and a stored text that is already longer is not cut.
    public static func typed(_ new: String, over old: String, limit: Int) -> String {
        if new.utf16.count <= limit || new.utf16.count < old.utf16.count { return new }
        return old.utf16.count > limit ? old : WorkoutWrites.limited(new, to: limit)
    }
}
