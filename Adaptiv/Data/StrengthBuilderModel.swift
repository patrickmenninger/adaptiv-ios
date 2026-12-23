import AdaptivKit
import Foundation
import Observation

/// The strength builder's form and what it needs. It loads once: nothing that happens later may
/// replace what was typed.
@MainActor
@Observable
final class StrengthBuilderModel {
    enum Target: Hashable {
        /// With the day it was asked for; nil is today.
        case create(CalendarDate?)
        case edit(UUID)
    }

    enum Phase: Equatable {
        case loading
        case failed(UserFacingError)
        /// A workout this builder does not edit.
        case unsupported(message: String, hint: String)
        case ready
    }

    let target: Target
    private(set) var phase = Phase.loading
    private(set) var planning: PlanningViewData?
    /// The workout being edited, as loaded: an edit names its revision.
    private(set) var plan: WorkoutPlan?
    var draft = StrengthDraft.new(on: CalendarDate.epoch)
    /// The days when planning on several; nil uses the one date of the draft.
    var days: [CalendarDate]?
    var dayError: String?
    var reason = ""
    /// The whole library, archived exercises included.
    private(set) var library: [PickerExercise] = []
    /// What an unchanged form would save.
    private var initial: StrengthPayload?
    @ObservationIgnored private var request = 0

    init(target: Target) {
        self.target = target
    }

    var isEditing: Bool { plan != nil }
    var unit: WeightUnit { planning?.units.weight ?? .kg }

    /// Whether leaving would lose something.
    var isDirty: Bool {
        guard phase == .ready, let initial else { return false }
        return draft.payload(unit: unit) != initial || (days.map { $0.count != 1 } ?? false)
    }

    /// Goals to choose from; an edit keeps its goal even if that has since been finished.
    var goals: [IDName] {
        guard let planning else { return [] }
        var goals = planning.goals
        if let id = plan?.goalId, !goals.contains(where: { $0.id == id }),
            let linked = planning.allGoals.first(where: { $0.id == id })
        {
            goals.append(linked)
        }
        return goals
    }

    var names: [UUID: String] {
        Dictionary(library.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    func exercise(_ id: UUID) -> PickerExercise? {
        library.first { $0.id == id }
    }

    /// Picked exercises go to the end; those new to the library are added to it.
    func add(_ picked: [PickerExercise]) {
        for row in picked where exercise(row.id) == nil {
            library.append(row)
        }
        draft.add(picked)
    }

    /// Loads the form, unless it is already there.
    func load(api: APIClient) async {
        guard phase != .ready else { return }
        await reload(api: api)
    }

    /// Loads the latest version, dropping what was typed.
    func reload(api: APIClient) async {
        request += 1
        let current = request
        phase = .loading
        do {
            async let context = api.planning()
            var view: WorkoutViewData?
            if case .edit(let id) = target {
                view = try await api.read(ViewRequest<WorkoutViewData>.workout(id))
            }
            let planning = try await context
            try Task.checkCancellation()
            guard current == request else { return }
            start(planning, view?.workout)
        } catch {
            guard current == request else { return }
            // A cancelled load leaves the placeholder; the next one starts over.
            if let failure = UserFacingError(error) { phase = .failed(failure) }
        }
    }

    private func start(_ planning: PlanningViewData, _ workout: WorkoutPlan?) {
        self.planning = planning
        library = planning.exercises
        days = nil
        dayError = nil
        reason = ""
        if let workout {
            if workout.kind.value != .strength {
                phase = .unsupported(
                    message: "Editing a workout comes in a later update.", hint: "Until then, use the web app.")
                return
            }
            if workout.status.value != .planned {
                phase = .unsupported(
                    message: "Cannot edit this workout",
                    hint: "Only planned workouts can be edited, and this one is \(workout.status.rawValue).")
                return
            }
            plan = workout
            draft = StrengthDraft(workout, unit: planning.units.weight)
        } else if case .create(let date) = target {
            draft = StrengthDraft.new(on: date ?? planning.today)
        }
        initial = draft.payload(unit: planning.units.weight)
        phase = .ready
    }
}
