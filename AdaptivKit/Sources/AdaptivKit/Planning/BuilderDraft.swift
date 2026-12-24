import Foundation

/// What a builder's form is made of: the fields around a workout and its content. The screens' shared
/// parts (loading, unsaved changes, saving) work on this.
public protocol BuilderDraft: Sendable, Equatable {
    associatedtype Payload: Sendable, Equatable

    var details: PlanDetails { get set }
    /// The draft as it would be saved. Two drafts with the same payload save the same workout.
    func payload(units: Units) -> Payload
    /// The workout to send, or what to fix.
    /// - Parameter names: Exercise names, to say which exercise is meant.
    func workout(units: Units, names: [UUID: String]) throws(PlanProblems) -> ScheduledWorkout
    /// The general workout to send: the same without a day, time, goal or phase.
    func template(units: Units, names: [UUID: String]) throws(PlanProblems) -> WorkoutDraft
    /// Without its content and planned time: "Start with nothing".
    var emptied: Self { get }
    /// As it is sent: what was left open is filled in or dropped.
    var forSaving: Self { get }
}

extension BuilderDraft {
    public var forSaving: Self { self }
}

extension BuilderDraft {
    public func template(units: Units, names: [UUID: String]) throws(PlanProblems) -> WorkoutDraft {
        try workout(units: units, names: names).workout
    }
}

extension StrengthDraft: BuilderDraft {
    public func payload(units: Units) -> StrengthPayload {
        payload(unit: units.weight)
    }

    public func workout(units: Units, names: [UUID: String]) throws(PlanProblems) -> ScheduledWorkout {
        try workout(unit: units.weight, names: names)
    }

    public var emptied: StrengthDraft {
        var draft = self
        draft.exercises = []
        draft.details.durationMinutes = ""
        draft.details.loadedDuration = nil
        return draft
    }
}
