import Foundation

// The review of a proposed plan: the web app's `plan/[proposalId]/page.tsx` and `review-form.tsx`,
// and the decision rules of `domain/coaching/plan-proposal.ts`.

public struct PlanReviewPage: Sendable, Equatable {
    public struct PhaseCard: Sendable, Equatable {
        /// "Race week (Custom)", or the phase's name alone.
        public let title: String
        /// "24 Dec 2026 – 1 Feb 2027 · 40 days".
        public let dates: String
        public let focus: String?
        /// Its share of the bar over the cards.
        public let days: Int
    }

    public struct Superseded: Sendable, Equatable {
        public let intro: String
        public let lines: [String]
    }

    public struct Milestone: Sendable, Equatable, Identifiable {
        /// Its index in the plan, which a decision names.
        public let id: Int
        public let name: String
        public let kind: String
        /// As proposed.
        public let date: CalendarDate
        /// Where no decision is offered.
        public let line: String
    }

    public struct Conflict: Sendable, Equatable, Identifiable {
        /// The planned workout.
        public let id: UUID
        public let title: String
        /// "26 Dec 2026 · Bike".
        public let detail: String
    }

    public static let title = "Review plan"
    public static let unreadableText =
        "This plan could not be read, so it cannot be applied. Ask your coach for a new plan."
    public static let unsupportedText = "This version of the app can't show this plan. Update the app to review it."
    public static let noMilestonesText = "Your coach did not propose any milestones."
    public static let milestoneHint = "Untick a milestone to leave it out, or change its date."
    public static let noPhasesText = "No phases were proposed."
    public static let conflictHint =
        "These planned workouts share a day with the plan. Keep both, or let the coach's workout replace them."
    public static let keepBothLabel = "Keep both"
    public static let replaceLabel = "Replace it with the coach's workout"
    public static let changesHint = "Your coach will build a new plan from your feedback on the next run."

    /// Set when there is no plan to show: nothing else is offered then.
    public let blockedText: String?
    public let subtitle: String
    /// Why nothing can be decided.
    public let notice: String?
    /// Why the plan cannot be accepted, though it can still be turned down.
    public let staleText: String?
    public let rationale: String
    public let overview: PlanOverview?
    public let phases: [PhaseCard]
    public let superseded: Superseded?
    public let milestones: [Milestone]
    public let conflicts: [Conflict]
    public let workoutCount: Int
    public let weeks: [PlanWeek]
    public let decisionNote: String?
    /// Reject and request changes are offered, and the choices for accepting.
    public let offersDecisions: Bool
    public let canAccept: Bool

    public init(_ view: PlanReviewViewData) {
        let plan = view.plan
        blockedText =
            plan != nil ? nil : view.planIsUnsupported ? Self.unsupportedText : Self.unreadableText
        subtitle = "A plan from your coach for \(view.goal.name). Nothing changes until you accept it."
        notice = plan == nil ? nil : Self.closedText(view)
        staleText = plan == nil ? nil : view.stale.map(Self.staleText)
        rationale = view.proposal.rationale
        overview = view.overview
        offersDecisions = view.reviewable && plan != nil
        canAccept = view.reviewable && plan != nil && !view.planIsUnsupported && view.stale == nil
        phases = (plan?.phases ?? []).map(Self.card)
        superseded = view.reviewable ? view.superseded.flatMap(Self.superseded) : nil
        milestones = (plan?.milestones ?? []).enumerated().map { index, milestone in
            let kind = GoalText.capitalized(milestone.kind?.rawValue ?? MilestoneKind.milestone.rawValue)
            return Milestone(
                id: index, name: milestone.name, kind: kind, date: milestone.date,
                line: "\(Self.day(milestone.date)) · \(milestone.name) (\(kind))")
        }
        conflicts = view.conflicts.map { conflict in
            let existing = conflict.existing
            let detail =
                existing.kind.value == .strength
                ? "Strength" : GoalText.capitalized(existing.sport?.rawValue ?? "")
            return Conflict(
                id: existing.id, title: existing.title, detail: "\(Self.day(existing.scheduledDate)) · \(detail)")
        }
        workoutCount = plan?.workouts.count ?? 0
        weeks =
            plan.map {
                PlanWeek.weeks(
                    $0.workouts, exercises: view.exercises, units: view.units, weekStart: view.weekStart,
                    phases: $0.phases)
            } ?? []
        decisionNote = view.proposal.decisionNote.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func day(_ date: CalendarDate) -> String {
        DateText.formatCalendarDate(date.description)
    }

    private static func closedText(_ view: PlanReviewViewData) -> String? {
        guard let reason = view.closedReason else { return nil }
        switch reason.value {
        case .notPending:
            let status = view.proposal.status.rawValue
            return switch view.proposal.status.value {
            case .applied: "You accepted this plan. Its workouts are on your calendar."
            case .rejected: "This plan was rejected."
            case .superseded: "A newer plan replaced this one."
            case .expired: "This plan expired."
            case .failed: "This plan could not be applied."
            default: "This plan is \(status)."
            }
        case .requestCancelled:
            return "You cancelled the request for this plan, so it can no longer be applied."
        case .goalClosed:
            return "This goal is no longer open, so the plan cannot be applied."
        case .notReviewable, nil:
            return "This plan can no longer be applied."
        }
    }

    private static func staleText(_ stale: PlanReviewViewData.Stale) -> String {
        var reasons: [String] = []
        if stale.firstWorkoutPast {
            reasons.append("This plan starts on \(day(stale.firstWorkoutDate)), which is no longer in the future")
        }
        if stale.pastPhaseCount > 0 {
            let count = stale.pastPhaseCount
            let phases = "\(count) \(count == 1 ? "phase ends" : "phases end") on or before today"
            reasons.append(stale.firstWorkoutPast ? "and \(phases)" : "In this plan, \(phases)")
        }
        return "\(reasons.joined(separator: " ")), so it can't be accepted. Ask your coach for a new plan."
    }

    private static func card(_ phase: StoredPlan.Phase) -> PhaseCard {
        let name = PlanText.phaseName(phase.name.rawValue)
        let label = phase.label ?? ""
        let days = HomeText.daysUntil(phase.startDate, phase.endDate) + 1
        return PhaseCard(
            title: label.isEmpty ? name : "\(label) (\(name))",
            dates: "\(day(phase.startDate)) – \(day(phase.endDate)) · \(days) days",
            focus: phase.focus.flatMap { $0.isEmpty ? nil : $0 }, days: days)
    }

    private static func superseded(_ superseded: PlanReviewViewData.Superseded) -> Superseded? {
        func line(_ phase: Phase) -> String {
            let label = phase.label ?? ""
            let name = label.isEmpty ? PlanText.phaseName(phase.name.rawValue) : label
            return "\(name) (\(day(phase.startDate)) – \(day(phase.endDate)))"
        }
        let count = superseded.trimmed.count + superseded.removed.count
        guard count > 0 else { return nil }
        return Superseded(
            intro: "Accepting replaces \(count) earlier \(count == 1 ? "phase" : "phases"):",
            lines: superseded.trimmed.map { "\(line($0.phase)) will end on \(day($0.newEndDate))" }
                + superseded.removed.map { "\(line($0)) will be removed" })
    }
}

/// What the user changed from the offered choices: every milestone kept on its date, every existing
/// workout kept.
public struct PlanReviewChoices: Sendable, Equatable {
    /// Milestone indexes left out.
    public var removed: Set<Int> = []
    /// Moved milestones, by index.
    public var dates: [Int: CalendarDate] = [:]
    /// Planned workouts to replace.
    public var replaced: Set<UUID> = []

    public init() {}

    /// The body of "Accept plan".
    public func decisions(for view: PlanReviewViewData) -> PlanDecisions {
        PlanDecisions(
            milestones: (view.plan?.milestones ?? []).enumerated().map { index, milestone in
                let keep = !removed.contains(index)
                return PlanDecisions.Milestone(
                    index: index, keep: keep, date: keep ? dates[index] ?? milestone.date : nil)
            },
            conflicts: view.conflicts.map { conflict in
                PlanDecisions.Conflict(
                    plannedWorkoutId: conflict.existing.id,
                    action: replaced.contains(conflict.existing.id) ? .replace : .keep)
            })
    }

    /// The first kept milestone the server would refuse, in its words.
    public func problem(for view: PlanReviewViewData) -> String? {
        for (index, milestone) in (view.plan?.milestones ?? []).enumerated() where !removed.contains(index) {
            let date = dates[index] ?? milestone.date
            if date <= view.today { return "\(milestone.name): the date must be in the future." }
            if let latest = view.milestoneDates?.max, date > latest {
                return "\(milestone.name): the date must be on or before \(latest)."
            }
        }
        return nil
    }
}

/// The note of a rejection and the feedback of a request for changes.
public enum PlanReviewText {
    /// Of both, in UTF-16 units as the web app counts.
    public static let limit = 2000

    /// Why the feedback cannot be sent; nil when it can.
    public static func feedbackProblem(_ text: String) -> String? {
        let trimmed = jsTrim(text)
        if trimmed.isEmpty { return "Describe what you would like changed." }
        if trimmed.utf16.count > limit { return "The feedback must be at most 2000 characters." }
        return nil
    }

    public static func changesBody(_ text: String) -> PlanChangesBody {
        PlanChangesBody(feedback: jsTrim(text))
    }

    public static func noteProblem(_ text: String) -> String? {
        jsTrim(text).utf16.count > limit ? "The note must be at most 2000 characters." : nil
    }

    /// Trimmed; blank is none.
    public static func rejectBody(_ text: String) -> PlanRejectBody {
        let trimmed = jsTrim(text)
        return PlanRejectBody(note: trimmed.isEmpty ? nil : trimmed)
    }
}
