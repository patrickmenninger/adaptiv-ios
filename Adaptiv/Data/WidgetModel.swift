import AdaptivKit
import Observation
import WidgetKit
import os

/// Fetches the week, hands it to the widget and holds it for the preview. A failure keeps what was
/// saved.
@MainActor
@Observable
final class WidgetModel {
    enum StoreProblem {
        /// This install has no App Group.
        case noSharing
        case notSaved
    }

    private(set) var snapshot: WidgetSnapshot?
    private(set) var error: UserFacingError?
    private(set) var isFetching = false
    private(set) var storeProblem: StoreProblem?
    @ObservationIgnored private var userId: String?
    /// Only the newest refresh may change what is held.
    @ObservationIgnored private var latest = 0
    @ObservationIgnored private var lastExtras: (revision: Int, date: Date)?

    private var logger: Logger { Logger(subsystem: "Adaptiv", category: "widget") }

    func refresh(userId: String, dependencies: AppDependencies, coach: CoachModel, revision: Int) async {
        let keeper = dependencies.widget
        // Taken before the request: after a sign-out its answer is not written.
        guard let ticket = await keeper.ticket(for: userId) else { return }
        if userId != self.userId {
            snapshot = nil
            storeProblem = nil
            lastExtras = nil
            self.userId = userId
        }
        latest += 1
        let request = latest
        isFetching = true
        error = nil
        if snapshot == nil {
            do {
                let stored = try await keeper.stored(ticket)
                if request == latest, snapshot == nil { snapshot = stored }
            } catch {
                logger.error("Reading the snapshot failed: \(String(describing: error), privacy: .public)")
            }
        }
        do {
            let week = try await dependencies.api.weekSummary()
            let timezone = try await timezone(
                userId: userId, dependencies: dependencies, coach: coach, revision: revision)
            try Task.checkCancellation()
            // The week first; the other widgets keep what they had until theirs is read.
            let fresh = WidgetSnapshot(week: week, timezone: timezone, extras: snapshot?.extras)
            var problem: StoreProblem?
            do {
                switch try await keeper.save(fresh, ticket: ticket) {
                case .saved: WidgetCenter.shared.reloadTimelines(ofKind: WeekWidgetKind.name)
                case .unchanged: break
                case .stale:
                    if request == latest { isFetching = false }
                    return
                }
            } catch {
                logger.error("Saving the snapshot failed: \(String(describing: error), privacy: .public)")
                problem = error as? WidgetStoreError == .noContainer ? .noSharing : .notSaved
            }
            guard request == latest else { return }
            snapshot = fresh
            storeProblem = problem
            isFetching = false
            if problem == nil { await refreshExtras(userId: userId, dependencies: dependencies, revision: revision) }
        } catch {
            let failure = UserFacingError(error)
            if failure != nil {
                logger.notice("Loading the week failed: \(String(describing: type(of: error)), privacy: .public)")
            }
            guard request == latest else { return }
            self.error = failure
            isFetching = false
        }
    }

    /// Three more requests, so only after a write or when the last ones are a while ago. What cannot be read
    /// stays as it was.
    private func refreshExtras(userId: String, dependencies: AppDependencies, revision: Int) async {
        if snapshot?.extras != nil, let last = lastExtras, last.revision == revision,
            last.date.timeIntervalSinceNow > -15 * 60
        {
            return
        }
        guard let ticket = await dependencies.widget.ticket(for: userId) else { return }
        let api = dependencies.api
        async let calendar = try? api.read(ViewRequest<CalendarViewData>.calendar(.month))
        let home = try? await api.home()
        var goal: GoalViewData?
        if let id = home?.goal?.id { goal = try? await api.read(ViewRequest<GoalViewData>.goal(id)) }
        let training = await calendar?.training
        guard userId == self.userId, let current = snapshot, home != nil || training != nil else { return }
        let fresh = WidgetSnapshot(
            week: current.week, timezone: current.timezone,
            extras: WidgetExtras(home: home, goal: goal, training: training, old: current.extras))
        do {
            guard try await dependencies.widget.save(fresh, ticket: ticket) != .stale else { return }
            for kind in WidgetKinds.extras { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
            guard userId == self.userId else { return }
            snapshot = fresh
            lastExtras = (revision, Date())
        } catch {
            logger.error("Saving the other widgets failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// The profile's timezone. The coach view, loaded at the same moments, holds it; only if that
    /// failed are the settings asked for.
    private func timezone(
        userId: String, dependencies: AppDependencies, coach: CoachModel, revision: Int
    ) async throws -> String {
        await coach.load(userId: userId, dependencies: dependencies, revision: revision)
        if coach.state.error == nil, !coach.state.isFetching, let content = coach.state.content {
            return content.value.timezone
        }
        return try await dependencies.api.settings().profile.timezone
    }
}
