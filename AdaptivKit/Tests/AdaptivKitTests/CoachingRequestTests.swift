import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let base = "https://project.example.test/functions/v1/api/v1/"
private let upper = "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE"
private let lower = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
private let other = "11111111-2222-4333-8444-555555555555"
private let id = UUID(uuidString: upper)!
private let otherID = UUID(uuidString: other)!
private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

/// Both sides as parsed JSON, so that the key sets and every `null` must match exactly.
private func expectJSON(_ data: Data?, _ expected: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let actual = try #require(data, sourceLocation: sourceLocation)
    let a = try #require(try JSONSerialization.jsonObject(with: actual) as? NSDictionary)
    let b = try #require(try JSONSerialization.jsonObject(with: Data(expected.utf8)) as? NSDictionary)
    #expect(a == b, "\(String(decoding: actual, as: UTF8.self))", sourceLocation: sourceLocation)
}

private let plainID = #"{"id":"\#(other)"}"#
private let started = #"{"id":"\#(other)","start":{"outcome":"failed","error":"Coach runner not configured"}}"#

@Suite struct CoachingViewRequestTests {
    private func url<Response>(_ request: ViewRequest<Response>) async throws -> String? {
        let h = Harness { _ in reply(200, "{}") }
        // The made-up answer does not decode; only the request matters.
        _ = try? await h.api.read(request)
        return await h.transport.requests.first?.url?.absoluteString
    }

    @Test func paths() async throws {
        #expect(try await url(.recovery(.week)) == base + "views/recovery?range=7")
        #expect(try await url(.recovery()) == base + "views/recovery?range=30")
        #expect(try await url(.recoveryGarmin(.quarter)) == base + "views/recovery/garmin?range=90")
        #expect(try await url(.goal(id)) == base + "views/goals/\(lower)")
        #expect(try await url(.planRequest(goalID: id)) == base + "views/goals/\(lower)/plan")
        #expect(
            try await url(.planReview(goalID: id, proposalID: otherID))
                == base + "views/goals/\(lower)/plan/\(other)")
        #expect(try await url(.coachReports()) == base + "views/coach/reports")
        #expect(
            try await url(.coachReports(before: "2026-12-23T06:40:03+00:00|a&b=c"))
                == base + "views/coach/reports?before=2026-12-23T06%3A40%3A03%2B00%3A00%7Ca%26b%3Dc")
        #expect(try await url(.coachReport(id)) == base + "views/coach/reports/\(lower)")
        #expect(try await url(.coachProposal(id)) == base + "views/coach/proposals/\(lower)")
        #expect(try await url(.coachMemory) == base + "views/coach/memory")
    }

    @Test func tabViews() async throws {
        let h = Harness { request in
            request.url?.path.hasSuffix("goals") == true
                ? reply(200, String(decoding: try fixture("goals"), as: UTF8.self))
                : reply(200, String(decoding: try fixture("coach"), as: UTF8.self))
        }
        _ = try await h.api.goals()
        _ = try await h.api.coach()
        let urls = await h.transport.requests.compactMap { $0.url?.absoluteString }
        #expect(urls == [base + "views/goals", base + "views/coach"])
    }
}

@Suite struct CoachingWriteTests {
    /// Sends one write and checks its path and body.
    private func expectWrite(
        _ path: String, _ body: String, answer: String = plainID, sourceLocation: SourceLocation = #_sourceLocation,
        _ call: (APIClient) async throws -> Void
    ) async throws {
        let h = Harness { _ in reply(200, answer) }
        try await call(h.api)
        let requests = await h.transport.requests
        #expect(requests.count == 1, sourceLocation: sourceLocation)
        let request = try #require(requests.first, sourceLocation: sourceLocation)
        #expect(request.httpMethod == "POST", sourceLocation: sourceLocation)
        #expect(request.url?.absoluteString == base + path, sourceLocation: sourceLocation)
        try expectJSON(request.httpBody, body, sourceLocation: sourceLocation)
    }

    @Test func createGoal() async throws {
        try await expectWrite(
            "goals/create",
            #"""
            {"name":"Race","priority":"primary","start_date":null,"target_date":null,"notes":null,
            "goal_type":"marathon","target_metrics":{}}
            """#
        ) {
            _ = try await $0.createGoal(
                GoalBody(name: "Race", priority: .primary, target: .marathon(finishTimeS: nil)))
        }
    }

    @Test(arguments: [
        (GoalTarget.ironman(finishTimeS: 1), "ironman", #"{"target_finish_time_s":1}"#),
        (.halfIronman(finishTimeS: 2), "half_ironman", #"{"target_finish_time_s":2}"#),
        (.marathon(finishTimeS: 3), "marathon", #"{"target_finish_time_s":3}"#),
        (.halfMarathon(finishTimeS: nil), "half_marathon", "{}"),
        (.fiveToTenK(distance: .fiveK, finishTimeS: nil), "5k_10k", #"{"distance":"5k"}"#),
        (
            .fiveToTenK(distance: .tenK, finishTimeS: 2700), "5k_10k",
            #"{"distance":"10k","target_finish_time_s":2700}"#
        ),
        (.cyclingEvent(distanceKm: 160.5, finishTimeS: nil), "cycling_event", #"{"distance_km":160.5}"#),
        (.cyclingEvent(distanceKm: nil, finishTimeS: 5), "cycling_event", #"{"target_finish_time_s":5}"#),
        (
            .strength(lifts: [TargetLift(exerciseName: "Squat", weightKg: 142.5, reps: 3)]), "strength",
            #"{"lifts":[{"exercise_name":"Squat","weight_kg":142.5,"reps":3}]}"#
        ),
        (.strength(lifts: nil), "strength", "{}"),
        (.generalFitness, "general_fitness", "{}"),
        (.custom, "custom", "{}"),
    ])
    func goalTargets(target: GoalTarget, type: String, metrics: String) throws {
        let body = GoalBody(name: "G", priority: .secondary, target: target)
        try expectJSON(
            try JSONEncoder().encode(body),
            #"{"name":"G","priority":"secondary","start_date":null,"target_date":null,"notes":null,"#
                + #""goal_type":"\#(type)","target_metrics":\#(metrics)}"#)
    }

    /// The stamp goes back exactly as it came, with all its digits.
    @Test func updateGoal() async throws {
        let stamp = "2026-12-23T07:40:01.59944+00:00"
        try await expectWrite(
            "goals/\(lower)/update",
            #"""
            {"name":"Race","priority":"secondary","start_date":"2027-01-01","target_date":"2027-03-01",
            "notes":"n","goal_type":"custom","target_metrics":{},"expected_updated_at":"\#(stamp)"}
            """#,
            answer: #"{"id":"\#(upper)","updated_at":"2026-12-23T08:00:00.000001+00:00"}"#
        ) {
            let result = try await $0.updateGoal(
                id,
                GoalUpdateBody(
                    goal: GoalBody(
                        name: "Race", priority: .secondary, startDate: day("2027-01-01"),
                        targetDate: day("2027-03-01"), notes: "n", target: .custom),
                    expectedUpdatedAt: stamp))
            #expect(result.updatedAt == "2026-12-23T08:00:00.000001+00:00")
        }
    }

    @Test func goalStatusAndPrimary() async throws {
        try await expectWrite(
            "goals/\(lower)/status", #"{"status":"paused"}"#, answer: #"{"id":"\#(upper)","status":"paused"}"#
        ) {
            let result = try await $0.setGoalStatus(id, .paused)
            #expect(result.status == .known(.paused))
        }
        try await expectWrite(
            "goals/\(lower)/make-primary", "{}", answer: #"{"id":"\#(upper)","starts_later":null}"#
        ) {
            let result = try await $0.makeGoalPrimary(id)
            #expect(result.startsLater == nil)
        }
        try await expectWrite(
            "goals/\(lower)/make-primary", "{}", answer: #"{"id":"\#(upper)","starts_later":"2027-01-02"}"#
        ) {
            let result = try await $0.makeGoalPrimary(id)
            #expect(result.startsLater == day("2027-01-02"))
        }
    }

    @Test func milestones() async throws {
        let body = MilestoneBody(name: "Test", date: day("2027-02-01"), kind: .race)
        let json = #"{"name":"Test","date":"2027-02-01","kind":"race","notes":null}"#
        try await expectWrite("goals/\(lower)/milestones/create", json) {
            _ = try await $0.createMilestone(goalID: id, body)
        }
        try await expectWrite("goals/\(lower)/milestones/\(other)/update", json) {
            _ = try await $0.updateMilestone(goalID: id, milestoneID: otherID, body)
        }
        try await expectWrite("goals/\(lower)/milestones/\(other)/delete", "{}") {
            _ = try await $0.deleteMilestone(goalID: id, milestoneID: otherID)
        }
    }

    @Test func planRequests() async throws {
        try await expectWrite(
            "goals/\(lower)/plan-requests/create",
            #"{"answers":{"target_mode":"general","days_per_week":4,"hours":7.5,"gear":["bike","pool"]}}"#,
            answer: started
        ) {
            let result = try await $0.requestPlan(
                goalID: id,
                PlanRequestBody(answers: [
                    "target_mode": .string("general"), "days_per_week": .number(4), "hours": .number(7.5),
                    "gear": .list(["bike", "pool"]),
                ]))
            #expect(result.start.outcome == .known(.failed))
            #expect(result.start.error == "Coach runner not configured")
        }
        try await expectWrite("plan-requests/\(lower)/cancel", "{}") { _ = try await $0.cancelPlanRequest(id) }
        try await expectWrite(
            "plan-requests/\(lower)/retry", "{}",
            answer: #"{"id":"\#(other)","start":{"outcome":"queued","error":null}}"#
        ) {
            let result = try await $0.retryPlanRequest(id)
            #expect(result.start.outcome == .unknown("queued") && result.start.error == nil)
        }
    }

    @Test func cancelPlan() async throws {
        let answer = """
            {"id":"\(upper)","skipped_workouts":19,"phases_trimmed":1,"phases_deleted":2,"proposals_expired":3,
            "requests_cancelled":0}
            """
        try await expectWrite("plans/\(lower)/cancel", #"{"reason":null}"#, answer: answer) {
            let result = try await $0.cancelPlan(id, PlanCancelBody())
            #expect(result.skippedWorkouts == 19 && result.requestsCancelled == 0)
        }
        try await expectWrite("plans/\(lower)/cancel", #"{"reason":"Ill"}"#, answer: answer) {
            _ = try await $0.cancelPlan(id, PlanCancelBody(reason: "Ill"))
        }
    }

    @Test func planProposals() async throws {
        let answer = #"{"id":"\#(upper)","goal_id":"\#(other)","phases":2,"milestones":1,"workouts":9,"replaced":1}"#
        try await expectWrite(
            "plan-proposals/\(lower)/apply",
            #"""
            {"milestones":[{"index":0,"keep":true,"date":"2027-02-07"},{"index":1,"keep":false}],
            "conflicts":[{"planned_workout_id":"\#(lower)","action":"replace"},
            {"planned_workout_id":"\#(other)","action":"keep"}]}
            """#,
            answer: answer
        ) {
            let result = try await $0.applyPlanProposal(
                id,
                PlanDecisions(
                    milestones: [
                        .init(index: 0, keep: true, date: day("2027-02-07")), .init(index: 1, keep: false),
                    ],
                    conflicts: [
                        .init(plannedWorkoutId: id, action: .replace),
                        .init(plannedWorkoutId: otherID, action: .keep),
                    ]))
            #expect(result.workouts == 9 && result.goalId == otherID)
        }
        try await expectWrite("plan-proposals/\(lower)/apply", #"{"milestones":[],"conflicts":[]}"#, answer: answer) {
            _ = try await $0.applyPlanProposal(id, PlanDecisions(milestones: [], conflicts: []))
        }
        try await expectWrite("plan-proposals/\(lower)/reject", #"{"note":null}"#) {
            _ = try await $0.rejectPlanProposal(id, PlanRejectBody())
        }
        try await expectWrite(
            "plan-proposals/\(lower)/request-changes", #"{"feedback":"Less running"}"#, answer: started
        ) {
            _ = try await $0.requestPlanChanges(id, PlanChangesBody(feedback: "Less running"))
        }
    }

    @Test func coachProposalsAndMemory() async throws {
        let answer = """
            {"id":"\(upper)","applied_revision":null,"revised":[{"workout_id":"\(other)","revision":3}],
            "created":["\(other)"],"skipped":[]}
            """
        try await expectWrite("coach/proposals/\(lower)/approve", "{}", answer: answer) {
            let result = try await $0.approveCoachProposal(id)
            #expect(result.appliedRevision == nil && result.revised.first?.revision == 3)
            #expect(result.created == [otherID] && result.skipped.isEmpty)
        }
        try await expectWrite("coach/proposals/\(lower)/reject", #"{"note":null}"#) {
            _ = try await $0.rejectCoachProposal(id, ProposalRejectBody())
        }
        try await expectWrite("coach/proposals/\(lower)/reject", #"{"note":"No"}"#) {
            _ = try await $0.rejectCoachProposal(id, ProposalRejectBody(note: "No"))
        }
        try await expectWrite("coach/memory/\(lower)/delete", "{}") { _ = try await $0.deleteCoachMemory(id) }
    }
}
