import Foundation
import Testing

@testable import AdaptivKit

/// The recorded answers of the recovery, goal, plan and coach views, and copies of them with values
/// removed or unknown.

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }
private func seedID(_ number: Int) -> UUID {
    UUID(uuidString: "5eed0000-0000-4000-8000-" + String(String(number + 1_000_000_000_000).dropFirst()))!
}
private let demoGoal = UUID(uuidString: "0de0c0de-0000-4000-8000-000000000001")!

private func nulls(_ object: inout [String: Any], _ keys: [String]) {
    for key in keys { object[key] = NSNull() }
}

private func detail(_ name: String) throws -> ProposalViewData.Detail {
    let view = try decodeFixture(ProposalViewData.self, name)
    guard case .proposal(let detail) = view else {
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not a proposal"))
    }
    return detail
}

@Suite struct RecoveryFixtureTests {
    @Test func week() throws {
        let view = try decodeFixture(RecoveryViewData.self, "recovery-7")
        #expect(view.range == 7)
        #expect(view.from == day("2026-12-17") && view.to == day("2026-12-23"))
        // One night of the week has no sleep, and so no row.
        #expect(view.sleeps.count == 6)
        #expect(view.rows.count == 42)
        let night = try #require(view.latestSleep)
        #expect(night.calendarDate == day("2026-12-23"))
        #expect(night.totalSleepS == 24660 && night.sourceSleepScore == 76)
        #expect(night.napS == nil && night.unmeasurableS == 0)
        #expect(night.extraMetrics.utcOffsetStartMin == -300)
        #expect(night.extraMetrics.sleepScoreFeedback == nil)
        #expect(view.latest(.sleepScoreQualifier)?.valueText == "FAIR")
        #expect(view.latest(.sleepScoreQualifier)?.value == nil)
        #expect(view.latest(.respirationAvg)?.value == 14.4)
        #expect(view.latest(.restingHeartRate)?.unit == .known(.bpm))
        #expect(view.latest(.hrvWeeklyAvg) == nil)
    }

    @Test func month() throws {
        let view = try decodeFixture(RecoveryViewData.self, "recovery-30")
        #expect(view.range == 30)
        #expect(view.sleeps.count == 13 && view.rows.count == 94)
        #expect(view.sleeps.map(\.calendarDate) == view.sleeps.map(\.calendarDate).sorted())
    }

    @Test func missingAndUnknown() throws {
        let data = try edited("recovery-7") { object in
            object["latestSleep"] = NSNull()
            object["latest"] = [String: Any]()
            editEach(&object, "sleeps") {
                nulls(&$0, ["sleep_start", "sleep_end", "total_sleep_s", "deep_s", "source_sleep_score"])
                $0["extra_metrics"] = [String: Any]()
            }
            editFirst(&object, "rows") { $0["unit"] = "furlongs" }
        }
        let view = try decoded(RecoveryViewData.self, from: data)
        #expect(view.latestSleep == nil && view.latest.isEmpty)
        #expect(view.sleeps[0].totalSleepS == nil && view.sleeps[0].deepS == nil)
        #expect(view.sleeps[0].sleepStart == nil && view.sleeps[0].sourceSleepScore == nil)
        #expect(view.sleeps[0].extraMetrics.utcOffsetEndMin == nil)
        #expect(view.rows[0].unit == .unknown("furlongs"))
    }

    @Test func garminLoad() throws {
        let view = try decodeFixture(RecoveryGarminViewData.self, "recovery-garmin-30")
        #expect(view.range == 30 && view.load.count == 30)
        #expect(view.load.first?.date == day("2026-11-24"))
        #expect(view.load.filter { $0.value == nil }.count == 11)
        #expect(view.load.first { $0.date == day("2026-12-22") }?.value == 77)
        #expect(view.load.first { $0.date == day("2026-12-22") }?.count == 3)
    }
}

@Suite struct GoalFixtureTests {
    @Test func list() throws {
        let view = try decodeFixture(GoalsViewData.self, "goals")
        #expect(view.today == day("2026-12-23"))
        #expect(view.goals.count == 5)
        let demo = try #require(view.goals.first { $0.id == demoGoal })
        #expect(demo.goalType == .known(.halfIronman) && demo.priority == .known(.primary))
        #expect(demo.milestones.count == 4 && demo.startDate == nil)
    }

    @Test func listUnknownValues() throws {
        let data = try edited("goals") { object in
            editEach(&object, "goals") {
                $0["goal_type"] = "triathlon_relay"
                $0["priority"] = "tertiary"
                $0["status"] = "someday"
                $0["target_date"] = NSNull()
            }
        }
        let goal = try decoded(GoalsViewData.self, from: data).goals[0]
        #expect(goal.goalType == .unknown("triathlon_relay") && goal.priority == .unknown("tertiary"))
        #expect(goal.status == .unknown("someday") && goal.targetDate == nil)
    }

    @Test func withPlan() throws {
        let view = try decodeFixture(GoalViewData.self, "goal-with-plan")
        #expect(view.goal.id == demoGoal && view.role == .known(.primary))
        #expect(view.goal.updatedAt.hasPrefix("2026-12-23T"))
        #expect(view.goal.targetMetrics.targetFinishTimeS == 20400)
        #expect(view.goal.targetMetrics.distance == nil && view.goal.targetMetrics.lifts == nil)
        #expect(view.goal.milestones.count == 4)
        #expect(view.goal.image.src.hasPrefix("/goals/"))
        #expect(view.units.weight == .kg)
        #expect(view.progress.daysToTarget == 68 && view.progress.milestonesPast == 1)
        #expect(view.request == nil && view.startState == nil && view.primaryWithPlan == nil)
        let plan = try #require(view.plan)
        #expect(plan.week == 13 && plan.totalWeeks == 22 && !plan.openEnded)
        #expect(plan.upcomingCoachWorkouts == 19)
        #expect(plan.currentPhase?.name == .known(.build))
        #expect(plan.phases.count == 5)
        #expect(plan.overview?.progression.count == 5)
        #expect(plan.overview?.progression[0].weeklyVolume == "6-7 h")
    }

    @Test func withRequest() throws {
        let view = try decodeFixture(GoalViewData.self, "goal-with-request")
        #expect(view.request?.id == seedID(90))
        #expect(view.request?.status == .known(.pending))
        #expect(view.request?.proposalId == nil)
        #expect(view.startState == .notStarted)
        #expect(view.primaryWithPlan?.name == "Half Ironman")
        #expect(view.plan == nil && view.goal.targetMetrics.targetFinishTimeS == nil)
    }

    @Test func withPlanToReview() throws {
        let view = try decodeFixture(GoalViewData.self, "goal-with-review")
        #expect(view.request?.proposalId == seedID(700))
        #expect(view.request?.status == .known(.proposed))
        #expect(view.goal.goalType == .known(.fiveToTenK))
    }

    @Test(arguments: [
        (#"{"kind":"building","showRetry":true}"#, GoalViewData.StartState.building(showRetry: true)),
        (#"{"kind":"failed","error":"Coach runner not configured"}"#, .failed(error: "Coach runner not configured")),
        (#"{"kind":"failed","error":null}"#, .failed(error: nil)),
        (#"{"kind":"paused"}"#, .unknown("paused")),
    ])
    func startStates(json: String, state: GoalViewData.StartState) throws {
        #expect(try decoded(GoalViewData.StartState.self, from: Data(json.utf8)) == state)
    }

    @Test func missingValues() throws {
        let data = try edited("goal-with-plan") { object in
            edit(&object, "goal") {
                nulls(&$0, ["target_date", "notes"])
                $0["target_metrics"] = [String: Any]()
            }
            edit(&object, "progress") { nulls(&$0, ["daysToTarget"]) }
            edit(&object, "plan") { nulls(&$0, ["overview", "totalWeeks", "currentPhase"]) }
        }
        let view = try decoded(GoalViewData.self, from: data)
        #expect(view.goal.targetDate == nil && view.goal.notes == nil)
        #expect(view.goal.targetMetrics.targetFinishTimeS == nil)
        #expect(view.progress.daysToTarget == nil)
        #expect(view.plan?.overview == nil && view.plan?.totalWeeks == nil && view.plan?.currentPhase == nil)
    }
}

@Suite struct PlanFixtureTests {
    @Test func form() throws {
        guard case .form(let form) = try decodeFixture(PlanRequestViewData.self, "plan-request-form") else {
            Issue.record("not a form")
            return
        }
        #expect(form.goal.id == demoGoal && form.goal.goalType == .known(.halfIronman))
        #expect(form.questionnaireVersion == 2)
        #expect(form.initial == ["target_mode": .string("event"), "event_date": .string("2027-03-01")])
        #expect(form.prefilledFrom == .known(.goal))
        #expect(form.minEventDate == day("2026-12-24"))
    }

    @Test func formAnswerTypes() throws {
        let data = try edited("plan-request-form") { object in
            object["initial"] = ["days": 4.5, "gear": ["a", "b"], "odd": true, "none": NSNull()]
            object["prefilledFrom"] = "elsewhere"
        }
        guard case .form(let form) = try decoded(PlanRequestViewData.self, from: data) else {
            Issue.record("not a form")
            return
        }
        #expect(form.initial == ["days": .number(4.5), "gear": .list(["a", "b"])])
        #expect(form.prefilledFrom == .unknown("elsewhere"))
    }

    @Test func otherStates() throws {
        guard case .requestOpen(let goal, let request) = try decodeFixture(
            PlanRequestViewData.self, "plan-request-open")
        else {
            Issue.record("not an open request")
            return
        }
        #expect(goal.name == "Parity Autumn 10k")
        #expect(request.id == seedID(91) && request.proposalId == seedID(700))
        let closed = try edited("plan-request-open") { $0["state"] = "goal_closed" }
        #expect(try decoded(PlanRequestViewData.self, from: closed) == .goalClosed(goal: goal))
        let unknown = try edited("plan-request-open") { $0["state"] = "frozen" }
        #expect(try decoded(PlanRequestViewData.self, from: unknown) == .unknown("frozen"))
    }

    @Test func reviewable() throws {
        let view = try decodeFixture(PlanReviewViewData.self, "plan-review")
        #expect(view.reviewable && view.stale == nil && view.closedReason == nil)
        #expect(view.proposal.id == seedID(700) && view.proposal.decisionNote == nil)
        #expect(view.units.pace == .km && view.weekStart == .monday)
        let plan = try #require(view.plan)
        #expect(!view.planIsUnsupported)
        #expect(plan.milestones.map(\.name) == ["Parity tune-up 5 km"])
        #expect(plan.milestones[0].kind == .known(.race) && plan.milestones[0].notes == nil)
        #expect(plan.phases.map(\.name) == [.known(.base), .known(.build)])
        #expect(plan.workouts.count == 2)
        #expect(plan.workouts[1].scheduledDate == day("2027-01-01"))
        #expect(plan.workouts[1].scheduledTime == nil)
        guard case .strength(let exercises) = plan.workouts[1].workout.content else {
            Issue.record("not strength")
            return
        }
        #expect(exercises[0].sets[0].targetWeightKg == 80 && exercises[0].sets[0].targetRpe == nil)
        #expect(view.conflicts.map(\.existing.title) == ["Long Ride", "Parity Target Strength"])
        #expect(view.conflicts[0].proposedIndexes == [0])
        #expect(view.milestoneDates?.max == day("2027-03-23"))
        #expect(view.superseded?.trimmed.isEmpty == true)
    }

    @Test func stale() throws {
        let view = try decodeFixture(PlanReviewViewData.self, "plan-review-stale")
        #expect(view.stale?.firstWorkoutDate == day("2026-12-03"))
        #expect(view.stale?.firstWorkoutPast == true)
        #expect(view.plan?.overview == nil && view.plan?.window == nil)
        #expect(view.superseded?.trimmed.first?.newEndDate == day("2026-12-02"))
        #expect(view.superseded?.trimmed.first?.phase.label == "Parity Earlier Base")
        #expect(view.superseded?.removed.map(\.name) == [.known(.build)])
    }

    @Test func unreadable() throws {
        let view = try decodeFixture(PlanReviewViewData.self, "plan-review-unreadable")
        #expect(view.plan == nil && !view.planIsUnsupported && !view.reviewable)
        #expect(view.request == nil && view.superseded == nil && view.milestoneDates == nil)
    }

    @Test func unknownValuesInAPlan() throws {
        let data = try edited("plan-review") { object in
            object["closedReason"] = "moved_away"
            edit(&object, "proposal") { $0["status"] = "parked" }
            edit(&object, "plan") { plan in editEach(&plan, "phases") { $0["name"] = "sharpen" } }
        }
        let view = try decoded(PlanReviewViewData.self, from: data)
        #expect(view.closedReason == .unknown("moved_away"))
        #expect(view.proposal.status == .unknown("parked"))
        #expect(view.plan?.phases[0].name == .unknown("sharpen"))
    }

    /// A workout this build cannot read makes the whole plan unreadable, never a shorter one.
    @Test func unknownWorkoutKind() throws {
        let data = try edited("plan-review") { object in
            edit(&object, "plan") { plan in editFirst(&plan, "workouts") { $0["kind"] = "yoga" } }
        }
        let view = try decoded(PlanReviewViewData.self, from: data)
        #expect(view.plan == nil && view.planIsUnsupported)
        #expect(view.proposal.id == seedID(700))
    }
}

@Suite struct CoachFixtureTests {
    @Test func coach() throws {
        let view = try decodeFixture(CoachViewData.self, "coach")
        #expect(view.primary?.id == demoGoal && view.hasActivePlan)
        #expect(view.weeklyReason == .known(.notEnabled))
        #expect(view.otherActivePlan == nil)
        #expect(view.pending.count == 15 && view.decided.count == 9)
        #expect(view.heads.count == 5)
        #expect(view.heads[seedID(30)]?.revision == 2)
        #expect(view.blocked[seedID(610)] == "A targeted workout is no longer planned")
        #expect(view.audited[seedID(611)] == [seedID(30)])
        #expect(view.latest?.report.id == seedID(71))
        #expect(view.latest?.recommendations.count == 3)
        #expect(view.earlier?.map(\.id) == [seedID(70)])
        #expect(view.hasMoreEarlier == false)
        let plan = try #require(view.pending.first { $0.id == seedID(703) })
        #expect(plan.changeType == .known(.newPlan))
        #expect(plan.payload?["goal_id"]?.stringValue == seedID(12).uuidString.lowercased())
        #expect(plan.policyResult?.rules == nil && plan.decidedAt == nil)
        let failed = try #require(view.decided.first { $0.id == seedID(617) })
        #expect(failed.status == .known(.failed) && failed.decisionNote == "The workout changed.")
        #expect(failed.policyResult?.rules?.count == 2)
    }

    /// A payload the coach wrote badly never fails the view.
    @Test func coachBadPayloadAndUnknownValues() throws {
        let data = try edited("coach") { object in
            object["weeklyReason"] = "on_holiday"
            object["primary"] = NSNull()
            object["latest"] = NSNull()
            object["blocked"] = nil
            object["earlier"] = nil
            object["hasMoreEarlier"] = nil
            editFirst(&object, "pending") {
                $0["payload"] = "not an object"
                $0["policy_result"] = ["rules": "none", "revisions": 3]
                $0["change_type"] = "teleport"
                $0["classification"] = "huge"
                $0["status"] = "parked"
            }
        }
        let view = try decoded(CoachViewData.self, from: data)
        #expect(view.weeklyReason == .unknown("on_holiday"))
        #expect(view.primary == nil && view.latest == nil && view.earlier == nil && view.hasMoreEarlier == nil)
        #expect(view.blocked.isEmpty)
        #expect(view.pending[0].payload == .string("not an object"))
        #expect(view.pending[0].policyResult?.rules == nil && view.pending[0].policyResult?.revisions == nil)
        #expect(view.pending[0].changeType == .unknown("teleport"))
        #expect(view.pending[0].classification == .unknown("huge"))
        #expect(view.pending[0].status == .unknown("parked"))
        #expect(view.pending.count == 15)
    }

    @Test func reports() throws {
        let list = try decodeFixture(ReportsViewData.self, "coach-reports")
        #expect(list.rows.map(\.id) == [seedID(71), seedID(70)])
        #expect(list.nextCursor == nil && !list.older)
        let view = try decodeFixture(ReportViewData.self, "coach-report")
        #expect(view.report.id == seedID(71))
        #expect(view.report.bodyMd.hasPrefix("# Weekly review\n"))
        #expect(view.report.bodyMd.count > 3000)
        #expect(view.recommendations.count == 3)
    }

    @Test func memory() throws {
        let view = try decodeFixture(MemoryViewData.self, "coach-memory")
        #expect(view.notes.count == 4)
        #expect(view.notes[0].category == .known(.trainingResponse) && view.notes[0].goalName == "Half Ironman")
        let retired = try #require(view.notes.first { $0.status == .known(.retired) })
        #expect(retired.retiredReason == "No longer true (fictional).")
        let data = try edited("coach-memory") { object in
            editEach(&object, "notes") {
                $0["category"] = "dreams"
                nulls(&$0, ["evidence_from", "evidence_to", "goal_id", "goalName", "retired_reason"])
            }
        }
        let note = try decoded(MemoryViewData.self, from: data).notes[0]
        #expect(note.category == .unknown("dreams"))
        #expect(note.evidenceFrom == nil && note.goalId == nil && note.goalName == nil)
    }
}

@Suite struct ProposalFixtureTests {
    @Test func planPointer() throws {
        let view = try decodeFixture(ProposalViewData.self, "proposal-plan")
        #expect(view == .planReview(proposalId: seedID(700), goalId: seedID(11)))
        let data = try edited("proposal-plan") { $0["goalId"] = NSNull() }
        #expect(try decoded(ProposalViewData.self, from: data) == .planReview(proposalId: seedID(700), goalId: nil))
        let unknown = try edited("proposal-plan") { $0["state"] = "sealed" }
        #expect(try decoded(ProposalViewData.self, from: unknown) == .unknown("sealed"))
    }

    @Test func revise() throws {
        let view = try detail("proposal-revise")
        #expect(view.proposal.changeType == .known(.replaceExercise))
        #expect(view.targets == [seedID(30)] && view.canApprove && view.canReject)
        #expect(view.proposal.decidedAt == nil && view.proposal.appliedRevision == nil)
        guard case .revise(let items) = view.diff else {
            Issue.record("not a revision")
            return
        }
        #expect(items[0].changes == [.init(label: "Exercise swapped", before: "Barbell Row", after: "Pull-ups")])
        #expect(items[0].replacement == nil)
        #expect(view.exercises[0].instructions == nil)
    }

    @Test func edit() throws {
        guard case .revise(let items) = try detail("proposal-edit").diff else {
            Issue.record("not a revision")
            return
        }
        #expect(items[0].replacement?.after == ["Leg Press — 1 set: 10 reps @ 120 kg"])
        #expect(items[0].date == day("2026-12-29"))
    }

    @Test func remove() throws {
        guard case .remove(let workout, let reason) = try detail("proposal-remove").diff else {
            Issue.record("not a removal")
            return
        }
        #expect(workout.id == seedID(32) && workout.status == .known(.planned))
        #expect(reason == "Fictional: too much volume that week.")
    }

    @Test func create() throws {
        let view = try detail("proposal-create")
        #expect(view.proposal.changeType == .known(.extendPlan))
        #expect(view.policyRules.map(\.passed) == [true, false])
        guard case .create(let workouts) = view.diff else {
            Issue.record("not new workouts")
            return
        }
        #expect(workouts.map(\.workout.title) == ["Parity Extension Run", "Parity Extension Ride"])
        #expect(workouts[0].goalId == demoGoal && workouts[0].phaseId == nil)
        #expect(workouts[0].workout.plannedDurationS == 1800)
    }

    @Test func blockedAndDecided() throws {
        let blocked = try detail("proposal-blocked")
        #expect(!blocked.canApprove && blocked.canReject)
        #expect(blocked.blockers.count == 2)
        let decided = try detail("proposal-decided")
        #expect(decided.diff == nil && !decided.canApprove && !decided.canReject)
        #expect(decided.proposal.status == .known(.failed) && decided.proposal.decidedAt != nil)
        #expect(decided.affectedWorkouts.map(\.id) == [seedID(32)])
    }

    @Test(arguments: [
        (#"{"ok":false,"reason":"The workout is gone"}"#, ProposalDiff.invalid(reason: "The workout is gone")),
        (#"{"ok":true,"type":"merge"}"#, .unknown("merge")),
        (
            #"{"ok":true,"type":"create","workouts":[{"kind":"yoga","title":"x","scheduled_date":"2026-12-24"}]}"#,
            .unknown("create")
        ),
    ])
    func otherDiffs(json: String, diff: ProposalDiff) throws {
        #expect(try decoded(ProposalDiff.self, from: Data(json.utf8)) == diff)
    }
}
