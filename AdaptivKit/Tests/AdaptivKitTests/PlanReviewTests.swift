import Foundation
import Testing

@testable import AdaptivKit

struct PlanReviewTests {
    private func view(_ data: Data) throws -> PlanReviewViewData {
        try decoded(PlanReviewViewData.self, from: data)
    }

    private func recorded(_ name: String = "plan-review") throws -> PlanReviewViewData {
        try decodeFixture(PlanReviewViewData.self, name)
    }

    /// The reviewable plan, no longer so, for `reason`.
    private func closed(_ reason: String, status: String = "pending") throws -> PlanReviewPage {
        PlanReviewPage(
            try view(
                edited("plan-review") {
                    $0["reviewable"] = false
                    $0["closedReason"] = reason
                    $0["superseded"] = NSNull()
                    edit(&$0, "proposal") {
                        $0["status"] = status
                        $0["decision_note"] = "Too much running."
                    }
                }))
    }

    @Test func reviewablePlan() throws {
        let page = PlanReviewPage(try recorded())
        #expect(page.offersDecisions)
        #expect(page.canAccept)
        #expect(page.blockedText == nil)
        #expect(page.notice == nil)
        #expect(page.staleText == nil)
        #expect(page.subtitle == "A plan from your coach for Parity Autumn 10k. Nothing changes until you accept it.")
        #expect(page.phases.map(\.title) == ["Base", "Build"])
        #expect(page.phases.first?.dates == "24 Dec 2026 – 1 Feb 2027 · 40 days")
        #expect(page.superseded == nil)
        #expect(page.milestones.map(\.line) == ["6 Feb 2027 · Parity tune-up 5 km (Race)"])
        #expect(page.conflicts.map(\.detail) == ["26 Dec 2026 · Bike", "26 Dec 2026 · Strength"])
        #expect(page.workoutCount == 2)
    }

    @Test func stalePlan() throws {
        let page = PlanReviewPage(try recorded("plan-review-stale"))
        #expect(page.offersDecisions)
        #expect(!page.canAccept)
        #expect(
            page.staleText
                == "This plan starts on 3 Dec 2026, which is no longer in the future, so it can't be accepted. "
                + "Ask your coach for a new plan.")
        #expect(page.superseded?.intro == "Accepting replaces 2 earlier phases:")
        #expect(
            page.superseded?.lines == [
                "Parity Earlier Base (13 Nov 2026 – 12 Jan 2027) will end on 2 Dec 2026",
                "Build (22 Jan 2027 – 21 Feb 2027) will be removed",
            ])
    }

    @Test(arguments: [
        (
            true, 2,
            "This plan starts on 3 Dec 2026, which is no longer in the future and 2 phases end on or before today"
        ),
        (false, 1, "In this plan, 1 phase ends on or before today"),
    ])
    func staleReasons(firstPast: Bool, phases: Int, start: String) throws {
        let data = try edited("plan-review-stale") {
            edit(&$0, "stale") {
                $0["firstWorkoutPast"] = firstPast
                $0["pastPhaseCount"] = phases
            }
        }
        #expect(
            PlanReviewPage(try view(data)).staleText
                == "\(start), so it can't be accepted. Ask your coach for a new plan.")
    }

    @Test func unreadableAndUnsupportedPlans() throws {
        let unreadable = PlanReviewPage(try recorded("plan-review-unreadable"))
        #expect(unreadable.blockedText == PlanReviewPage.unreadableText)
        #expect(!unreadable.canAccept)
        #expect(!unreadable.offersDecisions)

        let unsupported = try view(
            edited("plan-review") {
                edit(&$0, "plan") { editFirst(&$0, "workouts") { $0["kind"] = "mobility" } }
            })
        #expect(unsupported.planIsUnsupported)
        let page = PlanReviewPage(unsupported)
        #expect(page.blockedText == PlanReviewPage.unsupportedText)
        #expect(!page.canAccept)
        #expect(!page.offersDecisions)
        #expect(page.weeks.isEmpty)
    }

    @Test(arguments: [
        ("applied", "You accepted this plan. Its workouts are on your calendar."),
        ("rejected", "This plan was rejected."),
        ("superseded", "A newer plan replaced this one."),
        ("expired", "This plan expired."),
        ("failed", "This plan could not be applied."),
        ("parked", "This plan is parked."),
    ])
    func decidedPlan(status: String, text: String) throws {
        let page = try closed("not_pending", status: status)
        #expect(page.notice == text)
        #expect(!page.offersDecisions)
        #expect(!page.canAccept)
        #expect(page.decisionNote == "Too much running.")
    }

    @Test(arguments: [
        ("request_cancelled", "You cancelled the request for this plan, so it can no longer be applied."),
        ("not_reviewable", "This plan can no longer be applied."),
        ("goal_closed", "This goal is no longer open, so the plan cannot be applied."),
        ("something_new", "This plan can no longer be applied."),
    ])
    func closedReasons(reason: String, text: String) throws {
        let page = try closed(reason)
        #expect(page.notice == text)
        #expect(!page.canAccept)
    }

    @Test func planWithoutMilestonesPhasesOrOverview() throws {
        let data = try edited("plan-review") {
            $0["overview"] = NSNull()
            edit(&$0, "plan") {
                $0["milestones"] = [Any]()
                $0["phases"] = [Any]()
            }
        }
        let bare = try view(data)
        let page = PlanReviewPage(bare)
        #expect(page.milestones.isEmpty)
        #expect(page.phases.isEmpty)
        #expect(page.overview == nil)
        #expect(page.canAccept)
        #expect(PlanReviewChoices().decisions(for: bare).milestones.isEmpty)
    }

    @Test func replacedConflictAndMovedMilestone() throws {
        let plan = try recorded()
        var choices = PlanReviewChoices()
        choices.replaced = [try #require(plan.conflicts.last).existing.id]
        #expect(choices.decisions(for: plan).conflicts.map(\.action) == [.keep, .replace])

        choices.dates[0] = CalendarDate("2027-03-24")
        #expect(choices.problem(for: plan) == "Parity tune-up 5 km: the date must be on or before 2027-03-23.")
        // A milestone that is left out has no date to refuse, and sends none.
        choices.removed = [0]
        #expect(choices.problem(for: plan) == nil)
        let sent = try JSONSerialization.jsonObject(with: JSONEncoder().encode(choices.decisions(for: plan)))
        let milestones = try #require((sent as? [String: Any])?["milestones"] as? [[String: Any]])
        #expect(milestones.first?.keys.sorted() == ["index", "keep"])
    }

    @Test func feedbackAndNote() {
        #expect(PlanReviewText.feedbackProblem("  \n") == "Describe what you would like changed.")
        #expect(PlanReviewText.feedbackProblem(String(repeating: "a", count: 2000) + " ") == nil)
        #expect(
            PlanReviewText.feedbackProblem(String(repeating: "a", count: 2001))
                == "The feedback must be at most 2000 characters.")
        #expect(PlanReviewText.changesBody(" Less running. ").feedback == "Less running.")
        #expect(PlanReviewText.rejectBody("  ").note == nil)
        #expect(PlanReviewText.rejectBody(" No. ").note == "No.")
        #expect(
            PlanReviewText.noteProblem(String(repeating: "a", count: 2001))
                == "The note must be at most 2000 characters.")
    }

    // MARK: - Lost answers

    @Test func lostAcceptAndReject() throws {
        let pending = try recorded()
        let id = pending.proposal.id
        func after(_ status: String) throws -> PlanReviewViewData {
            try view(edited("plan-review") { edit(&$0, "proposal") { $0["status"] = status } })
        }
        #expect(PlanWrite.accept(id).shown(inReview: pending) == nil)
        #expect(PlanWrite.accept(id).shown(inReview: try after("applied")) == PlanText.applied)
        #expect(PlanWrite.accept(id).shown(inReview: try after("approved")) == PlanText.applied)
        #expect(PlanWrite.accept(id).shown(inReview: try after("rejected")) == nil)
        #expect(PlanWrite.reject(id).shown(inReview: try after("rejected")) == PlanText.rejected)
        #expect(PlanWrite.reject(id).shown(inReview: pending) == nil)
        #expect(PlanWrite.accept(UUID()).shown(inReview: try after("applied")) == nil)
    }

    @Test func lostRequestForChanges() throws {
        let goal = try decodeFixture(GoalViewData.self, "goal-with-review")
        let old = try #require(goal.request?.id)
        let proposal = try recorded().proposal.id
        // The request that is still there is the old one.
        #expect(PlanWrite.requestChanges(proposal, previousRequest: old).shown(in: goal) == nil)
        let new = try decoded(
            GoalViewData.self,
            from: edited("goal-with-review") {
                edit(&$0, "request") {
                    $0["id"] = "00000000-0000-4000-8000-00000000f001"
                    $0["status"] = "pending"
                }
            })
        #expect(PlanWrite.requestChanges(proposal, previousRequest: old).shown(in: new) == PlanText.changesRequested)
        #expect(PlanWrite.accept(proposal).shown(in: new) == nil)
    }
}
