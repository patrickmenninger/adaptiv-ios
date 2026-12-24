import AdaptivKit
import Foundation
import Observation

/// What a builder is opened for.
enum BuilderTarget: Hashable {
    /// With the day it was asked for; nil is today.
    case create(CalendarDate?)
    case edit(UUID)
    /// A general workout, which has no day.
    case createTemplate
    case editTemplate(UUID)
    /// Started at once from the "Start workout" sheet; it may take the place of one planned today.
    case adhoc([StartRules.Replaceable])

    var isTemplate: Bool {
        switch self {
        case .createTemplate, .editTemplate: true
        case .create, .edit, .adhoc: false
        }
    }

    var isAdhoc: Bool {
        if case .adhoc = self { true } else { false }
    }
}

enum BuilderPhase: Equatable {
    case loading
    case failed(UserFacingError)
    /// A workout this builder does not edit.
    case unsupported(message: String, hint: String)
    case ready
}

/// What a builder loads: what its form needs, and the workout when one is edited.
struct BuilderData: Sendable {
    let planning: PlanningViewData
    let plan: WorkoutPlan?
    /// The general workout when one is edited.
    var template: TemplateDetailViewData.Template?

    static func load(_ target: BuilderTarget, api: APIClient) async throws -> BuilderData {
        async let context = api.planning()
        var view: WorkoutViewData?
        if case .edit(let id) = target {
            view = try await api.read(ViewRequest<WorkoutViewData>.workout(id))
        }
        var general: TemplateDetailViewData?
        if case .editTemplate(let id) = target {
            general = try await api.read(ViewRequest<TemplateDetailViewData>.template(id))
        }
        let planning = try await context
        try Task.checkCancellation()
        return BuilderData(planning: planning, plan: view?.workout, template: general?.template)
    }
}

/// A builder's form and what it needs. It loads once: nothing that happens later may replace what
/// was typed.
@MainActor
@Observable
final class BuilderModel<Draft: BuilderDraft> {
    let target: BuilderTarget
    /// What a new general workout is filled in with.
    let seed: TemplateSeed?
    /// The kind of workout this builder edits.
    private let kind: WorkoutKind
    private(set) var phase = BuilderPhase.loading
    private(set) var planning: PlanningViewData?
    /// The workout being edited, as loaded: an edit names its revision.
    private(set) var plan: WorkoutPlan?
    /// The general workout being edited, as loaded.
    private(set) var template: TemplateDetailViewData.Template?
    /// Of a workout started at once: the one planned today that it takes the place of.
    var replaces: UUID?
    var draft: Draft
    /// The days when planning on several; nil uses the one date of the draft.
    var days: [CalendarDate]?
    var dayError: String?
    var reason = ""
    /// The whole library, archived exercises included.
    private(set) var library: [PickerExercise] = []
    /// What was lifted last, by exercise. Nil until it is there; the form works without it.
    private(set) var last: ExercisesViewData?
    /// What an unchanged form would save.
    private var initial: Draft.Payload?
    @ObservationIgnored private var request = 0
    @ObservationIgnored private let blank: (CalendarDate) -> Draft
    @ObservationIgnored private let stored: (WorkoutPlan, Units) -> Draft
    @ObservationIgnored private let general: (WorkoutDraft, Units, CalendarDate) -> Draft?

    /// - Parameter loaded: What was already read, so that it is not asked for again.
    init(
        target: BuilderTarget, kind: WorkoutKind, blank: @escaping (CalendarDate) -> Draft,
        stored: @escaping (WorkoutPlan, Units) -> Draft,
        general: @escaping (WorkoutDraft, Units, CalendarDate) -> Draft?, loaded: BuilderData? = nil,
        seed: TemplateSeed? = nil
    ) {
        self.target = target
        self.seed = seed
        self.kind = kind
        self.blank = blank
        self.stored = stored
        self.general = general
        draft = blank(CalendarDate.epoch)
        if let loaded { start(loaded) }
    }

    var isEditing: Bool { plan != nil }
    /// Set once the form is there.
    var units: Units? { planning?.units }

    /// Whether leaving would lose something.
    var isDirty: Bool {
        guard phase == .ready, let initial, let units else { return false }
        return draft.forSaving.payload(units: units) != initial || (days.map { $0.count != 1 } ?? false)
    }

    /// Nobody typed a name yet.
    var isDefaultTitle: Bool { plan == nil && template == nil && seed == nil && draft.details.title == defaultTitle }

    private var defaultTitle: String { blank(CalendarDate.epoch).details.title }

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

    /// The problems of the form as it is now, for the lines under its fields.
    var problems: PlanProblems {
        guard let units else { return PlanProblems() }
        do throws(PlanProblems) {
            _ = try draft.forSaving.workout(units: units, names: names)
            return PlanProblems()
        } catch {
            return error
        }
    }

    /// "Last time 80 kg × 6".
    func lastText(_ id: UUID) -> String? {
        guard let last, let unit = last.unit else { return nil }
        return last.exercises.first { $0.id == id }?.last.map { "Last time \($0.text(unit))" } ?? "Not done yet"
    }

    /// A failure leaves the "last time" lines out; nothing else needs this.
    func loadLast(api: APIClient) async {
        guard last == nil else { return }
        last = try? await api.read(ViewRequest<ExercisesViewData>.exercises(includeArchived: true))
    }

    func exercise(_ id: UUID) -> PickerExercise? {
        library.first { $0.id == id }
    }

    /// Picked exercises that are new to the library are added to it.
    func addToLibrary(_ picked: [PickerExercise]) {
        for row in picked where exercise(row.id) == nil {
            library.append(row)
        }
    }

    /// Loads the form, unless it is already there.
    func load(api: APIClient) async {
        guard phase != .ready else { return }
        // Only a form that was never there: an unsupported workout stays as it is.
        if case .unsupported = phase { return }
        await reload(api: api)
    }

    /// Loads the latest version, dropping what was typed.
    func reload(api: APIClient) async {
        request += 1
        let current = request
        phase = .loading
        do {
            let data = try await BuilderData.load(target, api: api)
            guard current == request else { return }
            start(data)
        } catch {
            guard current == request else { return }
            // A cancelled load leaves the placeholder; the next one starts over.
            if let failure = UserFacingError(error) { phase = .failed(failure) }
        }
    }

    private func start(_ data: BuilderData) {
        let planning = data.planning
        self.planning = planning
        library = planning.exercises
        days = nil
        dayError = nil
        reason = ""
        if let workout = data.plan {
            // A cardio workout of a sport this build does not know would be saved as another one.
            if workout.kind.value != kind || (kind == .cardio && workout.sport?.value == nil) {
                phase = .unsupported(
                    message: "This version of the app cannot edit this workout.",
                    hint: "Until then, use the web app.")
                return
            }
            if workout.status.value != .planned {
                phase = .unsupported(
                    message: "Cannot edit this workout",
                    hint: "Only planned workouts can be edited, and this one is \(workout.status.rawValue).")
                return
            }
            plan = workout
            draft = stored(workout, planning.units)
        } else if let loaded = data.template {
            if loaded.archivedAt != nil {
                phase = .unsupported(
                    message: "Cannot edit this workout",
                    hint: "This workout is archived and can't be edited. Restore it first.")
                return
            }
            guard loaded.kind.value == kind, let made = general(loaded.payload, planning.units, planning.today)
            else {
                phase = .unsupported(
                    message: "This version of the app cannot edit this workout.",
                    hint: "Until then, use the web app.")
                return
            }
            template = loaded
            draft = made
        } else if let seed {
            guard let made = general(seed.workout, planning.units, planning.today) else {
                phase = .unsupported(
                    message: "This version of the app cannot save this workout.",
                    hint: "Until then, use the web app.")
                return
            }
            draft = made
        } else if case .create(let date) = target {
            draft = blank(date ?? planning.today)
        } else {
            draft = blank(planning.today)
        }
        initial = draft.forSaving.payload(units: planning.units)
        phase = .ready
    }
}

extension BuilderModel where Draft == StrengthDraft {
    static func strength(
        _ target: BuilderTarget, loaded: BuilderData? = nil, seed: TemplateSeed? = nil
    ) -> BuilderModel<StrengthDraft> {
        BuilderModel<StrengthDraft>(
            target: target, kind: .strength, blank: {
                var draft = StrengthDraft.new(on: $0)
                // One started at once needs no name of its own.
                if !target.isAdhoc { draft.details.title = "" }
                return draft
            },
            stored: { StrengthDraft($0, unit: $1.weight) },
            general: { StrengthDraft(template: $0, units: $1, date: $2) }, loaded: loaded, seed: seed)
    }
}

extension BuilderModel where Draft == CardioDraft {
    /// The bars over the steps, as typed so far.
    var shape: WorkoutShape? {
        units.map {
            WorkoutShape(draft.forSaving.previewSteps(units: $0), sport: draft.sport, unit: $0.distance,
                paceUnit: $0.pace.forSport(draft.sport.rawValue))
        }
    }

    /// - Parameter sport: Of a new workout; an edit takes the stored one.
    static func cardio(
        _ sport: Sport, _ target: BuilderTarget, loaded: BuilderData? = nil, seed: TemplateSeed? = nil
    ) -> BuilderModel<CardioDraft> {
        BuilderModel<CardioDraft>(
            target: target, kind: .cardio, blank: {
                var draft = CardioDraft.new(sport, on: $0)
                if sport == .other { draft.details.title = "Cardio" }
                return draft
            },
            stored: { CardioDraft($0, units: $1).forEditing },
            general: { CardioDraft(template: $0, units: $1, date: $2)?.forEditing }, loaded: loaded, seed: seed)
    }
}
