import Foundation

/// What the "Start workout" sheet offers and when nothing may be started
/// (`start-workout-sheet.tsx` and `domain/plan/adhoc.ts`). The types it offers are `PlanType`, and
/// each starts as the builder's new workout of that type.
public enum StartRules {
    public static let blockedMessage = "Finish or discard your current workout first."
    public static let unsure =
        "The workout may have started. Check for a workout in progress before trying again."
    public static let notStarted = "The workout was not started. You can try again."

    /// A workout planned for today that the new one may take the place of.
    public struct Replaceable: Sendable, Hashable, Identifiable {
        public let id: UUID
        public let title: String

        public init(id: UUID, title: String) {
            self.id = id
            self.title = title
        }

        public var label: String { "Replace: \(title)" }
    }

    public static func replaceable(_ view: HomeViewData) -> [Replaceable] {
        view.replaceable.map { Replaceable(id: $0.id, title: $0.title) }
    }

    /// From a calendar answer: today's workouts that are still only planned.
    public static func replaceable(_ entries: [CalendarEntry], today: CalendarDate) -> [Replaceable] {
        entries.compactMap { entry in
            guard case .planned(let planned) = entry, planned.date == today, planned.status.value == .planned
            else { return nil }
            return Replaceable(id: planned.id, title: planned.title)
        }
    }

    /// The running workout, which blocks every start. The answer about it, once there is one, is newer
    /// than what a page was loaded with.
    public static func running(_ session: ActiveSessionViewData?, page: UUID?) -> UUID? {
        session.map { $0.session?.id } ?? page
    }

    /// After a start whose answer was lost: the workout in progress, if there is one, is the one to
    /// show; with none, nothing was started.
    public static func started(_ view: ActiveSessionViewData) -> UUID? {
        view.session?.id
    }
}
