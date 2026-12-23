import Foundation

/// A write about a plan or its request. It is never sent again by itself: after a lost answer the goal
/// or the review is read again, and this says what came of it. A request may start a real coach run.
public enum PlanWrite: Sendable, Equatable {
    case request
    case retry(UUID)
    case cancelRequest(UUID)
    case cancelPlan(UUID)
    /// The decisions about a proposed plan, by the proposal's id.
    case accept(UUID)
    case reject(UUID)
    /// Rejects the proposal and opens a new request after `previousRequest`.
    case requestChanges(UUID, previousRequest: UUID?)

    /// What to say when the write shows in the goal; nil when it does not.
    public func shown(in view: GoalViewData) -> String? {
        switch self {
        case .request:
            // There was none open when the form was offered.
            switch view.request?.status.value {
            case .pending, .claimed, .proposed: PlanStartText.sent
            default: nil
            }
        case .retry(let id):
            if view.request?.id != id {
                nil
            } else if view.startState == .building(showRetry: false) {
                PlanStartText.starting
            } else if view.request?.status.value == .proposed {
                "A plan is ready to review."
            } else {
                nil
            }
        case .cancelRequest(let id):
            view.request?.id != id || view.request?.status.value == .cancelled ? "Request cancelled." : nil
        case .cancelPlan(let id):
            view.plan?.id != id ? PlanText.cancelled(skipped: nil) : nil
        case .requestChanges(_, let previous):
            // A new open request.
            switch view.request?.status.value {
            case .pending, .claimed, .proposed:
                view.request?.id != previous ? PlanText.changesRequested : nil
            default: nil
            }
        case .accept, .reject:
            // These are read from the review.
            nil
        }
    }

    /// What to say when an accept or a reject shows in the review; nil when it does not.
    public func shown(inReview view: PlanReviewViewData) -> String? {
        let status = view.proposal.status.value
        switch self {
        case .accept(let id):
            return view.proposal.id == id && (status == .applied || status == .approved) ? PlanText.applied : nil
        case .reject(let id):
            return view.proposal.id == id && status == .rejected ? PlanText.rejected : nil
        case .request, .retry, .cancelRequest, .cancelPlan, .requestChanges:
            return nil
        }
    }

    /// For a lost answer whose change does not show.
    public var unsure: String {
        switch self {
        case .request: "The plan request may not have been sent. Check the goal before trying again."
        case .retry: "The retry may not have started. Check the goal before trying again."
        case .cancelRequest: "The request may not have been cancelled. Check the goal before trying again."
        case .cancelPlan: "The plan may not have been cancelled. Check the goal before trying again."
        case .accept: "The plan may not have been accepted. Check the goal before trying again."
        case .reject: "The plan may not have been rejected. Check the goal before trying again."
        case .requestChanges: "Your request may not have been sent. Check the goal before trying again."
        }
    }
}

/// What a start of the coach came to. The request is saved in every case.
public enum PlanStartText {
    public static let starting = "Your coach is starting."
    public static let sent = "Your plan request was sent."
    private static let recently = "Your coach was started recently. Try again in a few minutes."

    public struct Message: Sendable, Equatable {
        public let isError: Bool
        public let text: String
    }

    /// After a new request.
    public static func created(_ start: CoachStarted.Start) -> Message {
        switch start.outcome.value {
        case .fired: Message(isError: false, text: starting)
        case .skipped: Message(isError: true, text: "\(sent) \(recently)")
        case .failed: Message(isError: true, text: "The coach couldn't start: \(start.error ?? "unknown error")")
        case nil: Message(isError: false, text: sent)
        }
    }

    /// After "Retry".
    public static func retried(_ start: CoachStarted.Start) -> Message {
        switch start.outcome.value {
        case .fired: Message(isError: false, text: starting)
        case .skipped: Message(isError: true, text: recently)
        case .failed:
            Message(isError: true, text: "The coach still couldn't start: \(start.error ?? "unknown error")")
        case nil: Message(isError: false, text: "The retry was sent.")
        }
    }
}

/// The reason of a plan's cancellation.
public enum PlanCancelReason {
    public static let limit = 500

    /// Trimmed; blank is none.
    public static func body(_ text: String) -> PlanCancelBody {
        let trimmed = jsTrim(text)
        return PlanCancelBody(reason: trimmed.isEmpty ? nil : trimmed)
    }
}
