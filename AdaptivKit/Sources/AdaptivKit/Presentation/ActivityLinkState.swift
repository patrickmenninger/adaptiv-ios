import Foundation

/// The activity page's "Linked workout" section: the web app's `activities/[id]/link-section.tsx` and
/// what its page hands it.
///
/// Garmin activity data, so it is only kept in memory (rule P34-2).
public struct ActivityLinkState: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case suggested, confirmed
        /// A status from a newer server. Nothing is offered, because no action is known to be right.
        case unknown
    }

    public enum Destination: Sendable, Equatable {
        case session(UUID)
        case plan(UUID)
    }

    public struct Linked: Sendable, Equatable {
        public let status: Status
        public let chip: String
        /// Only of a suggestion that has a score.
        public let score: String?
        /// Nil only for an unknown status whose workout is not named.
        public let title: String?
        public let date: String?
        public let destination: Destination?
        public let isLinkedAutomatically: Bool
        public let unlinkExplanation: String
    }

    /// A workout the link can be pointed at by hand.
    public struct Option: Sendable, Equatable, Identifiable {
        public let target: ActivityLinkTarget
        public let label: String
        public var id: ActivityLinkTarget { target }
    }

    public static let undoExplanation =
        "Removing the mark puts this activity back in review, and the next sync may suggest a match again."
    public static let removeRejectionExplanation =
        "Deleting the rejected suggestion lets the next sync suggest a match again."
    public static let unknownStatusExplanation =
        "This version of the app does not know this link's status. Update the app, or change it in the web app."

    /// Nil: not linked. A rejected link is not one.
    public let linked: Linked?
    /// The first line when there is no link.
    public let notLinkedTitle: String
    public let options: [Option]
    /// Garmin's type key.
    public let sport: String?
    public let replaceOptions: [ReviewOption]
    /// Add, replace and "not a workout": only while nothing has claimed the activity.
    public let showsReviewActions: Bool
    public let showsDismiss: Bool
    public let showsUndoDismiss: Bool
    public let showsRemoveRejection: Bool

    public init(_ view: ActivityViewData, now: Date = Date()) {
        let linked = Self.linked(view, now: now)
        // As on the web: a link that names no workout tells nothing about a rejection.
        let isRejected =
            view.link.map { $0.status == .known(.rejected) && ($0.session != nil || $0.plan != nil) } ?? false
        self.linked = linked
        notLinkedTitle =
            "Not linked"
            + (view.dismissed ? " (marked as not a workout)" : isRejected ? " (suggestion rejected)" : "")
        options = Self.options(view)
        sport = view.activity.sport
        replaceOptions = view.replaceOptions
        showsReviewActions = linked == nil || linked?.status == .suggested
        showsDismiss = !view.dismissed
        showsUndoDismiss = linked == nil && view.dismissed
        showsRemoveRejection = linked == nil && isRejected
    }

    private static func linked(_ view: ActivityViewData, now: Date) -> Linked? {
        guard let link = view.link else { return nil }
        let status: Status
        switch link.status {
        case .known(.suggested): status = .suggested
        case .known(.confirmed): status = .confirmed
        case .known(.rejected): return nil
        case .unknown: status = .unknown
        }

        let title: String?
        let date: String?
        let destination: Destination?
        if let session = link.session {
            title = session.title
            date = DateText.formatDateTime(session.startedAt.date, timeZone: view.timezone, now: now)
            destination = .session(session.id)
        } else if let plan = link.plan {
            title = plan.title
            date = DateText.formatCalendarDate(plan.scheduledDate.description, style: .weekday)
            destination = .plan(plan.id)
        } else {
            guard status == .unknown else { return nil }
            title = nil
            date = nil
            destination = nil
        }

        let chip =
            switch status {
            case .suggested: "Suggested match"
            case .confirmed: "Confirmed"
            case .unknown: "Unknown link status"
            }
        let score =
            status == .suggested
            ? link.matchScore.map { "Score \(JSNumber.string(JSNumber.round($0 * 100)))%" } : nil
        return Linked(
            status: status, chip: chip, score: score, title: title, date: date, destination: destination,
            isLinkedAutomatically: status == .confirmed && link.linkedBySync,
            unlinkExplanation: ActivityFormat.unlinkExplanation(link))
    }

    private static func options(_ view: ActivityViewData) -> [Option] {
        let sessions = view.candidates.sessions.map { session in
            let time = TimeFormat.formatInstantTime12(session.startedAt.date, timeZone: view.timezone) ?? ""
            return Option(target: .session(session.id), label: "\(session.title), logged \(time)")
        }
        let plans = view.candidates.plans.map { plan in
            let time = plan.scheduledTime.map { " \(TimeFormat.formatTime12($0) ?? "")" } ?? ""
            return Option(target: .plan(plan.id), label: "\(plan.title), planned\(time)")
        }
        return sessions + plans
    }
}

/// Every write the activity page can make about its activity.
public enum ActivityLinkAction: Hashable, Sendable {
    case confirm
    case reject
    case link(ActivityLinkTarget)
    case unlink
    case add
    case replace(planId: UUID)
    case dismiss
    case undoDismiss
    case removeRejection

    /// Whether the activity as read again shows what was asked for, for a write that got no answer.
    /// - Parameter before: What was on screen when the action was chosen.
    public func tookEffect(before: ActivityViewData, after: ActivityViewData) -> Bool {
        let link = after.link
        let isConfirmed = link?.status == .known(.confirmed)
        let isAdded = isConfirmed && link?.plan?.origin == .known(.garmin)
        switch self {
        case .confirm:
            guard isConfirmed, let old = before.link else { return false }
            if let session = old.session { return link?.session?.id == session.id }
            return old.plan != nil && link?.plan?.id == old.plan?.id
        case .reject:
            // Rejecting a match that made a Garmin session removes the link altogether.
            if link == nil { return before.link?.session?.source == .known(.garmin) }
            return link?.status == .known(.rejected)
        case .link(let target):
            guard isConfirmed else { return false }
            switch target {
            case .session(let id): return link?.session?.id == id
            case .plan(let id): return link?.plan?.id == id
            }
        case .unlink:
            // Undoing a completion by the sync leaves a rejection behind.
            return link == nil || link?.status == .known(.rejected)
        case .add:
            return isAdded
        case .replace(let planId):
            // An activity that was already added replaces nothing: the workout is then still planned.
            return isAdded && !after.replaceOptions.contains { $0.id == planId }
        case .dismiss:
            return after.dismissed
        case .undoDismiss:
            return !after.dismissed
        case .removeRejection:
            return link?.status != .known(.rejected)
        }
    }
}
