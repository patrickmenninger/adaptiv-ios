import Foundation

// Deciding a coach proposal: the web app's `proposals/[id]/actions.ts` and `decision-forms.tsx`, and
// what came of a decision whose answer was lost.

/// The note of a rejection.
public enum ProposalNote {
    /// In UTF-16 units, as the web app counts.
    public static let limit = 2000

    public static func problem(_ text: String) -> String? {
        jsTrim(text).utf16.count > limit ? "The note must be at most 2000 characters." : nil
    }

    /// Trimmed; blank is none.
    public static func body(_ text: String) -> ProposalRejectBody {
        let trimmed = jsTrim(text)
        return ProposalRejectBody(note: trimmed.isEmpty ? nil : trimmed)
    }
}

/// What the Coach page says after a decision.
public struct CoachDoneNotice: Sendable, Equatable {
    public let text: String
    /// "View the workout".
    public let workoutID: UUID?

    public static let applied = "The change was applied to your plan."
    public static let rejected = "The proposal was rejected."

    public init(text: String, workoutID: UUID? = nil) {
        self.text = text
        self.workoutID = workoutID
    }

    /// The first revised workout, else the first added one.
    public init(approved: ProposalApproved) {
        self.init(text: Self.applied, workoutID: approved.revised.first?.workoutId ?? approved.created.first)
    }
}

/// A decision. It is never sent again by itself: after a lost answer the proposal is read again.
public enum ProposalWrite: Sendable, Equatable {
    case approve
    case reject

    public enum Found: Sendable, Equatable {
        case done(CoachDoneNotice)
        /// What to say; the proposal shows what it is now.
        case failed(String)
    }

    public static let notSaved =
        "Your decision was not saved because the server could not be reached. "
        + "Check your connection and try again."
    public static let unsure = "Your decision may not have been saved. Check the Coach page before trying again."

    /// What came of this decision about `id`; `view` is nil when the proposal could not be read.
    public func found(_ id: UUID, in view: ProposalViewData?) -> Found {
        guard case .proposal(let detail) = view, detail.proposal.id == id else { return .failed(Self.unsure) }
        let status = detail.proposal.status
        switch (self, status.value) {
        case (_, .pending):
            return .failed(Self.notSaved)
        case (.approve, .applied), (.approve, .approved), (.approve, .autoApplied):
            return .done(CoachDoneNotice(text: CoachDoneNotice.applied))
        case (.reject, .rejected):
            return .done(CoachDoneNotice(text: CoachDoneNotice.rejected))
        default:
            let label = CoachProposalText.statusLabel(status.rawValue)
            return .failed("Your decision was not saved. This proposal is now: \(label).")
        }
    }
}
