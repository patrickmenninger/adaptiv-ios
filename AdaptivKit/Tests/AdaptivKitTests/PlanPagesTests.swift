import Foundation
import Testing

@testable import AdaptivKit

/// The goal page's plan and request, the request form and lost answers, on the recorded answers and on
/// copies of them with values changed.

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

private func detail(_ name: String, _ change: (inout [String: Any]) -> Void = { _ in }) throws -> GoalViewData {
    try decoded(GoalViewData.self, from: edited(name, change))
}

private func card(_ name: String, _ change: (inout [String: Any]) -> Void = { _ in }) throws -> PlanRequestCard {
    try #require(PlanRequestCard(detail(name, change)))
}

private func planCard(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> PlanCardPage {
    let view = try detail("goal-with-plan") { edit(&$0, "plan", change) }
    return PlanCardPage(try #require(view.plan), today: view.today, timezone: view.timezone)
}

private func requestForm(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> PlanRequestForm? {
    let data = try edited("plan-request-form", change)
    guard case .form(let form) = try decoded(PlanRequestViewData.self, from: data) else { return nil }
    return PlanRequestForm(form)
}

private func setState(_ object: inout [String: Any], _ kind: String, showRetry: Bool? = nil, error: String? = nil) {
    var state: [String: Any] = ["kind": kind]
    if let showRetry { state["showRetry"] = showRetry }
    if kind == "failed" { state["error"] = error.map { $0 as Any } ?? NSNull() }
    object["startState"] = state
}

private func setRequest(_ object: inout [String: Any], _ status: String) {
    edit(&object, "request") { $0["status"] = status }
}

@Suite struct PlanRequestCardTests {
    @Test func waitingAndNotStarted() throws {
        let card = try card("goal-with-request")
        #expect(
            card.lines.map(\.text) == [
                "Your coach hasn't started on this request.", "Your requested changes: Fictional: fewer weekday rides.",
            ])
        #expect(card.offersRetry && card.offersCancel && card.startLabel == nil && card.reviewProposalID == nil)
    }

    @Test func buildingAndFailed() throws {
        let fresh = try card("goal-with-request") { setState(&$0, "building", showRetry: false) }
        #expect(!fresh.offersRetry && fresh.offersCancel)
        #expect(fresh.lines.first?.text == "Your coach is building your plan. This usually takes a few minutes.")
        let slow = try card("goal-with-request") { setState(&$0, "building", showRetry: true) }
        #expect(slow.offersRetry && slow.lines[1].text == "Still waiting?")
        let failed = try card("goal-with-request") { setState(&$0, "failed", error: "Coach runner not configured") }
        #expect(failed.lines[0] == .init("The coach couldn't start.", .error))
        #expect(failed.lines[1].text == "Coach runner not configured" && failed.offersRetry)
        let unknown = try card("goal-with-request") { setState(&$0, "queued") }
        #expect(!unknown.offersRetry && unknown.offersCancel)
    }

    @Test func readyForReview() throws {
        let card = try card("goal-with-review")
        #expect(card.lines.map(\.text) == ["A plan is ready to review."])
        #expect(card.reviewProposalID?.uuidString.lowercased() == "5eed0000-0000-4000-8000-000000000700")
        #expect(card.offersCancel && !card.offersRetry)
    }

    @Test func endedRequests() throws {
        func ended(_ status: String, open: Bool = true) throws -> PlanRequestCard {
            try card("goal-with-review") {
                setRequest(&$0, status)
                $0["goalOpen"] = open
            }
        }
        #expect(try ended("failed").startLabel == "Try again")
        #expect(try ended("failed", open: false).startLabel == nil)
        #expect(try ended("accepted").lines.map(\.text) == ["Your last plan has ended."])
        #expect(try ended("accepted").startLabel == "Create a new plan with your coach")
        #expect(try ended("rejected").lines.map(\.text) == ["Your last request was rejected."])
        #expect(try ended("cancelled").startLabel == "Create a plan with your coach")
        let newer = try ended("paused_by_coach")
        #expect(newer.startLabel == nil && !newer.offersCancel && newer.lines.count == 1)
    }

    @Test func noRequestOrNoSection() throws {
        let card = try card("goal-with-plan")
        #expect(card.lines.isEmpty && card.startLabel == "Create a plan with your coach" && !card.offersCancel)
        #expect(PlanRequestCard(try detail("goal-with-plan") { $0["showPlanRequest"] = false }) == nil)
    }
}

@Suite struct PlanCardPageTests {
    @Test func recordedPlan() throws {
        let page = try planCard()
        #expect(page.meta == "Accepted 30 Sept 2026 · Build · Week 13 of 22")
        #expect(page.summary.hasPrefix("Synthetic demo plan"))
        #expect(page.upcomingCoachWorkouts == 19)
        let stages = try #require(page.overview).progression
        #expect(PlanText.stageTitle(stages[0]) == "Base")
        #expect(PlanText.stageTitle(stages[4]) == "Race week (Custom)")
    }

    @Test func positions() throws {
        #expect(try planCard { $0["totalWeeks"] = NSNull() }.meta.hasSuffix("· Week 13"))
        #expect(try planCard { $0["week"] = 0 }.meta.hasSuffix("· Starts 30 Sept 2026"))
        #expect(try planCard { $0["end_date"] = "2026-12-01" }.meta.hasSuffix("· Ended 1 Dec 2026"))
        #expect(try planCard { $0["currentPhase"] = NSNull() }.meta == "Accepted 30 Sept 2026 · Week 13 of 22")
    }

    @Test func noOverviewAndAnUnknownPhase() throws {
        let page = try planCard {
            $0["overview"] = NSNull()
            edit(&$0, "currentPhase") { $0["name"] = "race_block" }
        }
        #expect(page.overview == nil && page.summary == "No overview was recorded for this plan.")
        #expect(page.meta.contains("· Race block ·"))
    }

    @Test func words() {
        #expect(PlanText.cancelWarning(upcoming: 1).hasPrefix("1 upcoming coach workout will be marked skipped."))
        #expect(PlanText.cancelled(skipped: 1) == "Plan cancelled. 1 upcoming coach workout was marked skipped.")
        #expect(PlanText.cancelled(skipped: 0) == "Plan cancelled. 0 upcoming coach workouts were marked skipped.")
        #expect(PlanText.cancelled(skipped: nil) == "Plan cancelled.")
        #expect(PlanCancelReason.body("  \n ").reason == nil)
        #expect(PlanCancelReason.body(" moved ").reason == "moved")
    }
}

@Suite struct PlanRequestFormTests {
    @Test func recordedForm() throws {
        let form = try #require(try requestForm())
        #expect(form.stepCount == 4 && !form.hasChanges)
        #expect(form.text("event_date") == "2027-03-01" && form.isPicked("event", "target_mode"))
        #expect(form.questions(step: 0).map(\.id) == ["target_mode", "event_name", "event_date", "event_location"])
        #expect(form.problems == ["event_name": "Please fill out this field."])
        #expect(form.body == nil && form.eventDateNote == nil)
    }

    @Test func blanksAreLeftOutAndNeverZero() throws {
        var form = try #require(try requestForm())
        form.set("Race", for: "event_name")
        form.set("   ", for: "days_per_week")
        form.set("0", for: "longest_swim_m")
        form.set("", for: "hours_per_week")
        form.toggle("gym", for: "equipment")
        form.toggle("pool", for: "equipment")
        let body = try #require(form.body)
        #expect(
            body.answers == [
                "target_mode": .string("event"), "event_name": .string("Race"),
                "event_date": .string("2027-03-01"), "longest_swim_m": .number(0),
                "equipment": .list(["pool", "gym"]),
            ])
        form.toggle("gym", for: "equipment")
        form.toggle("pool", for: "equipment")
        #expect(form.body?.answers["equipment"] == nil)
    }

    @Test func hiddenAnswersGoBackToTheirStart() throws {
        var form = try #require(try requestForm())
        form.set("Race", for: "event_name")
        form.set("2027-04-01", for: "event_date")
        #expect(form.eventDateNote?.contains("(1 Mar 2027)") == true)
        form.set("general", for: "target_mode")
        #expect(form.questions(step: 0).map(\.id) == ["target_mode", "plan_weeks"])
        #expect(form.eventDateNote == nil && form.problems == ["plan_weeks": "Choose an option"])
        form.set("event", for: "target_mode")
        #expect(form.text("event_name") == "" && form.text("event_date") == "2027-03-01")
    }

    @Test func stepsAndTheStartDateRule() throws {
        var form = try #require(try requestForm { edit(&$0, "goal") { $0["start_date"] = "2027-01-04" } })
        form.set("Race", for: "event_name")
        form.set("2027-01-01", for: "event_date")
        #expect(
            form.problems == ["event_date": "The event must be on or after the goal's start date (Mon, Jan 4, 2027)."])
        form.set("9", for: "days_per_week")
        #expect(form.problems == ["days_per_week": "At most 7"])
        #expect(form.problems(step: 0).isEmpty && form.firstStep(with: form.problems.keys) == 1)
    }

    @Test func previousAnswersAreShownAsStored() throws {
        let form = try #require(
            try requestForm {
                $0["prefilledFrom"] = "previous_request"
                $0["initial"] = [
                    "target_mode": "general", "plan_weeks": "12", "hours_per_week": 7.5, "equipment": ["gym", "kayak"],
                    "experience": "expert",
                ] as [String: Any]
            })
        #expect(form.text("hours_per_week") == "7.5" && form.text("experience") == "")
        #expect(form.body?.answers["equipment"] == .list(["gym"]))
    }

    @Test func otherVersionsAndTypesAskNothing() throws {
        #expect(try requestForm { $0["questionnaireVersion"] = 3 } == nil)
        #expect(try requestForm { edit(&$0, "goal") { $0["goal_type"] = "triathlon_relay" } } == nil)
    }
}

@Suite struct PlanWriteTests {
    private let request = UUID(uuidString: "5eed0000-0000-4000-8000-000000000090")!
    private let plan = UUID(uuidString: "0de0c0de-0000-4000-8000-0000000000c1")!

    @Test func aLostRequestShowsAsAnOpenOne() throws {
        #expect(PlanWrite.request.shown(in: try detail("goal-with-request")) == "Your plan request was sent.")
        #expect(PlanWrite.request.shown(in: try detail("goal-with-review")) != nil)
        #expect(PlanWrite.request.shown(in: try detail("goal-with-plan")) == nil)
        #expect(PlanWrite.request.shown(in: try detail("goal-with-request") { setRequest(&$0, "cancelled") }) == nil)
    }

    @Test func aLostRetryShowsAsARunThatJustStarted() throws {
        let write = PlanWrite.retry(request)
        #expect(write.shown(in: try detail("goal-with-request")) == nil)
        let started = try detail("goal-with-request") { setState(&$0, "building", showRetry: false) }
        #expect(write.shown(in: started) == "Your coach is starting.")
        let old = try detail("goal-with-request") { setState(&$0, "building", showRetry: true) }
        #expect(write.shown(in: old) == nil)
    }

    @Test func lostCancellations() throws {
        let cancel = PlanWrite.cancelRequest(request)
        #expect(cancel.shown(in: try detail("goal-with-request")) == nil)
        #expect(cancel.shown(in: try detail("goal-with-request") { setRequest(&$0, "cancelled") }) != nil)
        #expect(cancel.shown(in: try detail("goal-with-plan")) == "Request cancelled.")
        let plan = PlanWrite.cancelPlan(plan)
        #expect(plan.shown(in: try detail("goal-with-plan")) == nil)
        #expect(plan.shown(in: try detail("goal-with-plan") { $0["plan"] = NSNull() }) == "Plan cancelled.")
    }

    @Test func startWords() throws {
        func start(_ outcome: String, _ error: String? = nil) throws -> CoachStarted.Start {
            let answer: [String: Any] = [
                "id": "5eed0000-0000-4000-8000-000000000090",
                "start": ["outcome": outcome, "error": error.map { $0 as Any } ?? NSNull()] as [String: Any],
            ]
            return try decoded(CoachStarted.self, from: JSONSerialization.data(withJSONObject: answer)).start
        }
        #expect(PlanStartText.created(try start("fired")).text == "Your coach is starting.")
        #expect(PlanStartText.created(try start("skipped")).text.hasPrefix("Your plan request was sent. "))
        #expect(PlanStartText.created(try start("failed", "No runner")).text == "The coach couldn't start: No runner")
        #expect(PlanStartText.retried(try start("failed")).text == "The coach still couldn't start: unknown error")
        #expect(PlanStartText.retried(try start("skipped")).isError)
    }
}
