import Foundation

/// What can be changed or done from a finished workout's page, and with which values. Garmin's values
/// are not among them.
public struct FinishedActions: Sendable, Equatable {
    /// Cardio results typed by hand.
    public struct Results: Sendable, Equatable {
        public let saved: CardioResults?
        public let sport: String?
        public let distanceUnit: DistanceUnit
    }

    public struct EditTime: Sendable, Equatable {
        public let startedAt: Date
        public let activeDurationS: Int?
        /// The profile's.
        public let timeZone: String
        /// "Started 3 Dec 2026, 6:30 PM, ended …, active 1:02:03."
        public let summary: String
    }

    public enum Template: Sendable, Equatable {
        case ready(WorkoutDraft)
        /// Why it cannot be a workout.
        case refused(String)
    }

    public let notes: SessionNotesInput
    /// Nil for strength and for an abandoned workout.
    public let results: Results?
    /// Nil where the times cannot be corrected.
    public let editTime: EditTime?
    /// What "Copy workout" asks.
    public let copyText: String
    /// Nil where there is nothing to save.
    public let template: Template?

    public static let copyTitle = "Copy this workout?"

    init(
        session: SessionInfo, timeZone: String, isCardio: Bool, results: Results?, template: Template?
    ) {
        notes = SessionNotesInput(session)
        let status = session.status.value
        self.results = status == .abandoned ? nil : results
        let isGarmin = session.source == .known(.garmin)
        self.template = isGarmin ? nil : template
        copyText =
            isCardio
            ? "Starts a new workout now with the same steps."
            : "Starts a new workout now with the exercises, sets and weights you logged."
        if !isGarmin, status == .completed || status == .incomplete,
            let started = TimeFormat.mediumDateTime12(session.startedAt.date, timeZone: timeZone)
        {
            var summary = "Started \(started)"
            if let ended = session.endedAt,
                let text = TimeFormat.mediumDateTime12(ended.date, timeZone: timeZone)
            {
                summary += ", ended \(text)"
            }
            if let active = session.activeDurationS { summary += ", active \(SessionClock.clock(active))" }
            editTime = EditTime(
                startedAt: session.startedAt.date, activeDurationS: session.activeDurationS, timeZone: timeZone,
                summary: summary + ".")
        } else {
            editTime = nil
        }
    }

    static func strength(_ view: FinishedStrengthView) -> FinishedActions {
        var template: Template?
        do throws(SessionCopy.Problem) {
            let workout = try SessionCopy.strength(
                title: view.plan?.title, plan: view.planAt?.workout, blocks: view.blocks, sets: view.sets)
            if case .strength(let exercises) = workout.content, !exercises.isEmpty { template = .ready(workout) }
        } catch {
            template = .refused(error.message)
        }
        return FinishedActions(
            session: view.session, timeZone: view.timezone, isCardio: false, results: nil, template: template)
    }

    static func cardio(_ view: FinishedCardioView) -> FinishedActions {
        // The steps as done; edited ones carry their own times, so the plan's total no longer applies.
        let steps = view.doneSteps.steps
        let template: Template? =
            steps.isEmpty
            ? nil
            : .ready(
                SessionCopy.cardio(
                    title: view.plan?.title, sport: view.plan?.sport?.rawValue, steps: steps,
                    plannedDurationS: view.doneSteps.edited ? nil : view.planAt?.workout.plannedDurationS))
        return FinishedActions(
            session: view.session, timeZone: view.timezone, isCardio: true,
            results: Results(
                saved: view.results, sport: view.plan?.sport?.rawValue, distanceUnit: view.units.distance),
            template: template)
    }
}
