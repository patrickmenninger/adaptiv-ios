import Foundation

/// The web app's words about a coaching plan.
public enum PlanText {
    public static func phaseName(_ raw: String) -> String {
        switch PhaseName(rawValue: raw) {
        case .base: "Base"
        case .build: "Build"
        case .peak: "Peak"
        case .taper: "Taper"
        case .recovery: "Recovery"
        case .custom: "Custom"
        // A phase from a newer server, made readable.
        case nil: GoalText.capitalized(raw.replacingOccurrences(of: "_", with: " "))
        }
    }

    /// "Race week (Custom)", or the phase's name alone.
    public static func stageTitle(_ stage: PlanOverview.Stage) -> String {
        let name = phaseName(stage.phase.rawValue)
        guard let label = stage.label, !label.isEmpty else { return name }
        return "\(label) (\(name))"
    }

    private static func upcoming(_ count: Int) -> String {
        count == 1 ? "1 upcoming coach workout" : "\(count) upcoming coach workouts"
    }

    public static func cancelWarning(upcoming count: Int) -> String {
        "\(upcoming(count)) will be marked skipped. Past workouts, milestones and your goal stay. "
            + "Weekly coaching stops until you accept a new plan."
    }

    /// Nil when the count is not known.
    public static func cancelled(skipped: Int?) -> String {
        guard let skipped else { return "Plan cancelled." }
        return "Plan cancelled. \(upcoming(skipped)) \(skipped == 1 ? "was" : "were") marked skipped."
    }

    // What the goal page says after a decision on the review page.
    public static let applied = "Plan accepted. Its phases, milestones and workouts are on your calendar."
    public static let rejected = "Plan rejected."
    public static let changesRequested = "Changes requested. Your coach will build a new plan on the next run."
}

/// Something the goal page says once, after a write made here or on a screen above it.
public struct GoalPageNotice: Sendable, Equatable {
    public let goalID: UUID
    public let isError: Bool
    public let text: String
    /// With "Plan a new one".
    public let offersNewPlan: Bool

    public init(goalID: UUID, isError: Bool = false, text: String, offersNewPlan: Bool = false) {
        self.goalID = goalID
        self.isError = isError
        self.text = text
        self.offersNewPlan = offersNewPlan
    }
}

/// The "Plan with your coach" part of the goal page: the web app's `plan-request.tsx`.
public struct PlanRequestCard: Sendable, Equatable {
    public enum Tone: Sendable, Equatable {
        case normal, muted, error
    }

    public struct Line: Sendable, Equatable {
        public let text: String
        public let tone: Tone

        public init(_ text: String, _ tone: Tone = .normal) {
            self.text = text
            self.tone = tone
        }
    }

    public static let title = "Plan with your coach"
    public static let cancelLabel = "Cancel request"
    public static let retryLabel = "Retry"
    public static let reviewLabel = "Review plan"

    public private(set) var lines: [Line] = []
    /// The request that "Retry" and "Cancel request" are about.
    public private(set) var requestID: UUID?
    public private(set) var offersRetry = false
    public private(set) var offersCancel = false
    public private(set) var reviewProposalID: UUID?
    /// The button that opens the questions.
    public private(set) var startLabel: String?

    /// Nil when the page has no such part.
    public init?(_ view: GoalViewData) {
        guard view.showPlanRequest else { return nil }
        let request = view.request
        requestID = request?.id
        let status = request?.status.value
        let isWaiting = status == .pending || status == .claimed
        if let request, isWaiting || view.startState != nil {
            waiting(view.startState)
            if let feedback = request.feedback, !feedback.isEmpty {
                lines.append(Line("Your requested changes: \(feedback)", .muted))
            }
            offersCancel = true
            return
        }
        let start: (String) -> String? = { view.goalOpen ? $0 : nil }
        switch status {
        case .proposed:
            lines.append(Line("A plan is ready to review."))
            reviewProposalID = request?.proposalId
            offersCancel = true
        case .failed:
            lines.append(Line("Your coach could not build a plan this time.", .error))
            startLabel = start("Try again")
        case .accepted where view.plan != nil:
            lines.append(Line("Your coach's plan was accepted."))
        case .accepted:
            // The accepted plan was cancelled or ended with the goal.
            lines.append(Line("Your last plan has ended.", .muted))
            startLabel = start("Create a new plan with your coach")
        case .cancelled, .rejected:
            lines.append(Line("Your last request was \(request?.status.rawValue ?? "").", .muted))
            startLabel = start("Create a plan with your coach")
        case .pending, .claimed, nil:
            if request == nil {
                startLabel = start("Create a plan with your coach")
            } else {
                lines.append(Line("Update the app to see your latest plan request.", .muted))
            }
        }
    }

    private mutating func waiting(_ state: GoalViewData.StartState?) {
        switch state {
        case .building(let showRetry):
            lines.append(Line("Your coach is building your plan. This usually takes a few minutes."))
            if showRetry { lines.append(Line("Still waiting?", .muted)) }
            offersRetry = showRetry
        case .failed(let error):
            lines.append(Line("The coach couldn't start.", .error))
            if let error, !error.isEmpty { lines.append(Line(error, .muted)) }
            offersRetry = true
        case .notStarted:
            lines.append(Line("Your coach hasn't started on this request."))
            offersRetry = true
        case .unknown, nil:
            lines.append(Line("Your request is waiting for your coach."))
        }
    }
}

/// "Your plan" on the goal page: the web app's `plan-card.tsx`.
public struct PlanCardPage: Sendable, Equatable {
    public static let title = "Your plan"
    public static let noOverview = "No overview was recorded for this plan."
    public static let overviewLabel = "Full plan overview"

    public let id: UUID
    public let summary: String
    /// "Accepted 30 Sept 2026 · Build · Week 13 of 22".
    public let meta: String
    public let overview: PlanOverview?
    public let upcomingCoachWorkouts: Int

    public init(_ plan: GoalViewData.Plan, today: CalendarDate, timezone: String) {
        id = plan.id
        overview = plan.overview
        summary = plan.overview?.summary ?? Self.noOverview
        upcomingCoachWorkouts = plan.upcomingCoachWorkouts

        let position =
            if plan.week == 0 {
                "Starts \(Self.date(plan.startDate))"
            } else if let total = plan.totalWeeks {
                today > plan.endDate ? "Ended \(Self.date(plan.endDate))" : "Week \(plan.week) of \(total)"
            } else {
                "Week \(plan.week)"
            }
        var parts: [String] = []
        if let accepted = DateText.today(in: timezone, now: plan.acceptedAt.date) {
            parts.append("Accepted \(Self.date(accepted))")
        }
        if let phase = plan.currentPhase { parts.append(Self.name(phase)) }
        parts.append(position)
        meta = parts.joined(separator: " · ")
    }

    private static func name(_ phase: Phase) -> String {
        if let label = phase.label, !label.isEmpty { return label }
        return PlanText.phaseName(phase.name.rawValue)
    }

    private static func date(_ date: CalendarDate) -> String {
        DateText.formatCalendarDate(date.description)
    }
}
