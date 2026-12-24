import Foundation

// What a list says about a coach proposal: the web app's `proposal-diff.ts` (labels and subject),
// `proposal-targets.ts` and `proposal-list.tsx`. The payload is as the coach wrote it, so any shape
// is accepted.

/// Where a proposal is opened.
public enum CoachProposalTarget: Sendable, Equatable, Hashable {
    /// A new plan has its own review on the goal.
    case planReview(goalID: UUID, proposalID: UUID)
    case proposal(UUID)
}

public enum CoachProposalText {
    private static let changeTypes: [String: String] = [
        "reduce_volume": "Reduce volume",
        "reduce_intensity": "Reduce intensity",
        "swap_workouts": "Swap two workouts",
        "move_workout": "Move a workout",
        "replace_exercise": "Replace an exercise",
        "add_workout": "Add a workout",
        "remove_workout": "Remove a workout",
        "edit_workout": "Edit a workout",
        "extend_plan": "Extend the plan",
        "new_plan": "New plan",
    ]

    private static let statuses: [String: String] = [
        "auto_applied": "Applied automatically",
        "applied": "Approved and applied",
        "approved": "Approved",
        "rejected": "Rejected",
        "superseded": "Replaced by a newer proposal",
        "expired": "Expired",
        "failed": "Could not be applied",
        "pending": "Waiting for your decision",
    ]

    private static let rules: [String: String] = [
        "change_type_eligible": "Change type can be minor",
        "payload_valid": "Proposal is well-formed",
        "workouts_exist": "Targeted workouts exist",
        "revision_unchanged": "Workouts unchanged since proposed",
    ]

    /// A policy rule in words; one without a name keeps its id, spaced and capitalised.
    public static func ruleLabel(_ id: String) -> String {
        if let label = rules[id] { return label }
        let spaced = id.replacingOccurrences(of: "_", with: " ")
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }

    public static func changeTypeLabel(_ type: String) -> String { changeTypes[type] ?? type }

    public static func statusLabel(_ status: String) -> String { statuses[status] ?? status }

    /// Workouts a stored proposal is about, as the server writes their ids.
    public static func targets(payload: JSONValue?, target: UUID?) -> [String] {
        var ids = ["workout_id", "workout_a_id", "workout_b_id"].compactMap { payload?[$0]?.stringValue }
        if let target, !ids.contains(target.wire) { ids.append(target.wire) }
        return ids
    }

    /// One line saying what a proposal is about.
    public static func subject(
        changeType: String, payload: JSONValue?, targets: [String], heads: [UUID: CoachViewData.Head]
    ) -> String {
        switch changeType {
        case "add_workout":
            return brief(payload?["workout"]) ?? "A new workout"
        case "extend_plan":
            var workouts: [JSONValue] = []
            if case .array(let items) = payload?["workouts"] { workouts = items }
            let dates = workouts.compactMap { $0["scheduled_date"]?.stringValue }
                .sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            guard let first = dates.first, let last = dates.last else { return "\(workouts.count) new workouts" }
            let noun = workouts.count == 1 ? "workout" : "workouts"
            return "\(workouts.count) new \(noun), \(day(first)) to \(day(last))"
        case "new_plan":
            return "A new training plan"
        default:
            let named = targets.compactMap { id in
                head(id, in: heads).map { "\($0.title) · \(day($0.scheduledDate.description))" }
            }
            return named.isEmpty ? "A workout that no longer exists" : named.joined(separator: " and ")
        }
    }

    public static func target(id: UUID, changeType: String, payload: JSONValue?) -> CoachProposalTarget {
        if changeType == "new_plan", let text = payload?["goal_id"]?.stringValue, let goalID = UUID(uuidString: text) {
            return .planReview(goalID: goalID, proposalID: id)
        }
        return .proposal(id)
    }

    /// Ids are compared as text, as the web app does.
    static func head(_ id: String, in heads: [UUID: CoachViewData.Head]) -> CoachViewData.Head? {
        guard let key = UUID(uuidString: id), key.wire == id else { return nil }
        return heads[key]
    }

    private static func brief(_ workout: JSONValue?) -> String? {
        guard let title = workout?["title"]?.stringValue else { return nil }
        guard let date = workout?["scheduled_date"]?.stringValue else { return title }
        return "\(title) · \(day(date))"
    }

    private static func day(_ date: String) -> String { DateText.formatCalendarDate(date) }
}
