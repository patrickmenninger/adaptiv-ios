import Foundation

// One coach proposal: the web app's `coach/proposals/[id]/page.tsx` and `diff-view.tsx`.

public struct ProposalPage: Sendable, Equatable {
    public struct BlockerNotice: Sendable, Equatable {
        /// The first blocker, set apart.
        public let blocker: String
        public let consequence: String
    }

    public struct Rule: Sendable, Equatable, Identifiable {
        public let id: String
        /// "Passed" or "Failed".
        public let outcome: String
        public let label: String
        public let reason: String
    }

    public struct Item: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let title: String
        public let date: String
        public let changes: [ProposalDiff.Item.Change]
        public let replacement: ProposalDiff.Item.Replacement?
        public var showsNoChange: Bool { changes.isEmpty && replacement == nil }
    }

    public struct Removal: Sendable, Equatable {
        public let id: UUID
        public let title: String
        /// "Mon, 28 Dec 2026 · currently planned".
        public let detail: String
        public let reason: String
    }

    public enum Changes: Sendable, Equatable {
        /// It cannot be applied as written.
        case invalid(String)
        case revise([Item])
        case remove(Removal)
        case create(count: String, weeks: [PlanWeek])
        /// Of a kind this build does not know.
        case unknown
    }

    public struct Decision: Sendable, Equatable {
        /// Why "Approve" is off, when there is something to say.
        public let blockedReason: String?
        public let canApprove: Bool
        public let canReject: Bool
    }

    public struct Workout: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let title: String
    }

    public struct Outcome: Sendable, Equatable {
        public let status: String
        /// " · 23 Dec 2026, 2:10 AM (America/New_York)".
        public let time: String?
        public let note: String?
        public let revision: String?
        public let workouts: [Workout]
    }

    public static let rationaleTitle = "Why the coach suggests this"
    public static let policyTitle = "Policy check"
    public static let policyHint = "Checked when the coach proposed this."
    public static let policyIntro =
        "Minor means it could be applied automatically if you turn that on in Settings. "
        + "Major means it needs your approval. This proposal is "
    public static let noRulesText = "No rule details were stored for this proposal."
    public static let pendingChangesTitle = "What would change"
    public static let proposedWorkoutsTitle = "The proposed workouts"
    public static let noChangeText = "No visible change to this workout."
    public static let nothingPlannedText = "Nothing planned."
    public static let coachReasonLabel = "Reason from the coach: "
    public static let removeHint =
        "Approving marks this workout as skipped with that reason. It stays in your history."
    public static let viewWorkoutLink = "View the workout"
    public static let unknownChangesText =
        "This version of the app can't show this change. Update the app to see it."
    public static let unknownBlockedReason =
        "This version of the app can't show this change, so it cannot be approved here. "
        + "Update the app to approve it. You can still reject it."
    public static let decisionTitle = "Your decision"
    public static let decisionHint =
        "Nothing changes until you approve. Approved changes are recorded in the workout's history."
    public static let approveLabel = "Approve and apply"
    public static let approvingLabel = "Applying…"
    public static let rejectTitle = "Reject"
    public static let noteLabel = "Note (optional)"
    public static let rejectLabel = "Reject this change"
    public static let rejectingLabel = "Rejecting…"
    public static let outcomeTitle = "Outcome"

    public let title: String
    public let classification: String
    public let isMinor: Bool
    public let status: String
    /// "· proposed 23 Dec 2026, 1:04 AM".
    public let proposed: String
    public let blockerNotice: BlockerNotice?
    public let rationale: String
    public let isPending: Bool
    public let rules: [Rule]
    public let changesTitle: String
    public let changes: Changes?
    /// While pending; else `outcome`.
    public let decision: Decision?
    public let outcome: Outcome?

    public init(_ view: ProposalViewData.Detail) {
        let proposal = view.proposal
        let pending = proposal.status.value == .pending
        isPending = pending
        title = CoachProposalText.changeTypeLabel(proposal.changeType.rawValue)
        isMinor = proposal.classification.value == .minor
        classification = isMinor ? "Minor" : "Major"
        status = CoachProposalText.statusLabel(proposal.status.rawValue)
        let created = TimeFormat.mediumDateTime12(proposal.createdAt.date, timeZone: view.timezone) ?? ""
        proposed = "· proposed \(created)"
        blockerNotice = view.blockers.first.map {
            BlockerNotice(
                blocker: "\($0).",
                consequence: view.targets.isEmpty
                    ? "Approving is turned off."
                    : "The diff below shows what would happen against the current workout, but approving is turned off."
            )
        }
        rationale = proposal.rationale
        rules = view.policyRules.map {
            Rule(
                id: $0.id, outcome: $0.passed ? "Passed" : "Failed", label: CoachProposalText.ruleLabel($0.id),
                reason: $0.reason)
        }
        changesTitle = pending ? Self.pendingChangesTitle : Self.proposedWorkoutsTitle
        changes = view.diff.map { Self.changes($0, view: view) }
        decision = pending ? Self.decision(view) : nil
        outcome = pending ? nil : Self.outcome(view)
    }

    /// The web app's reason first, then what only this build knows. The server's `canApprove` and
    /// `canReject` are obeyed as well.
    private static func decision(_ view: ProposalViewData.Detail) -> Decision {
        var reason: String?
        if let blocker = view.blockers.first {
            reason = "\(blocker). It cannot be approved. You can reject it and ask for a new review."
        } else if case .invalid(let why) = view.diff {
            reason = "It cannot be applied as written: \(why)."
        } else if case .unknown = view.diff {
            reason = unknownBlockedReason
        }
        return Decision(
            blockedReason: reason, canApprove: view.canApprove && reason == nil, canReject: view.canReject)
    }

    private static func changes(_ diff: ProposalDiff, view: ProposalViewData.Detail) -> Changes {
        switch diff {
        case .invalid(let reason):
            return .invalid("This proposal cannot be applied as written: \(reason).")
        case .revise(let items):
            return .revise(
                items.map {
                    Item(
                        id: $0.workoutId, title: $0.title, date: day($0.date, .weekdayYear), changes: $0.changes,
                        replacement: $0.replacement)
                })
        case .remove(let workout, let reason):
            return .remove(
                Removal(
                    id: workout.id, title: workout.title,
                    detail: "\(day(workout.date, .weekdayYear)) · currently \(workout.status.rawValue)",
                    reason: reason))
        case .create(let workouts):
            let exercises = view.exercises.map {
                PlanExercise(
                    id: $0.id, name: $0.name, category: $0.category, equipment: $0.equipment, primaryMuscles: nil,
                    secondaryMuscles: nil)
            }
            let noun = workouts.count == 1 ? "workout" : "workouts"
            return .create(
                count: "\(workouts.count) new \(noun) would be added to your calendar.",
                weeks: PlanWeek.weeks(workouts, exercises: exercises, units: view.units, weekStart: view.weekStart))
        case .unknown:
            return .unknown
        }
    }

    private static func outcome(_ view: ProposalViewData.Detail) -> Outcome {
        let proposal = view.proposal
        let time = proposal.decidedAt.flatMap {
            TimeFormat.mediumDateTime12($0.date, timeZone: view.timezone)
        }
        return Outcome(
            status: CoachProposalText.statusLabel(proposal.status.rawValue),
            time: time.map { " · \($0) (\(view.timezone))" },
            note: proposal.decisionNote.flatMap { $0.isEmpty ? nil : $0 },
            revision: proposal.appliedRevision.map { "Applied as revision \($0)." },
            workouts: view.affectedWorkouts.map {
                Workout(id: $0.id, title: "\($0.title) · \(day($0.scheduledDate, .medium))")
            })
    }

    private static func day(_ date: CalendarDate, _ style: CalendarDateStyle) -> String {
        DateText.formatCalendarDate(date.description, style: style)
    }
}

/// What the screen says when there is no proposal to show.
public enum ProposalPageText {
    public static let title = "Proposed change"
    public static let unknownStateText =
        "This version of the app can't show this proposal. Update the app to see it."
    public static let planWithoutGoalText =
        "This is a new training plan, but its goal could not be found, so it cannot be reviewed here."
}
