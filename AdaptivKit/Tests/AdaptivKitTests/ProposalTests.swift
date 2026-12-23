import Foundation
import Testing

@testable import AdaptivKit

/// What the proposal page and its writes do where the web app has nothing to compare with.
struct ProposalTests {
    private func detail(
        _ name: String, _ change: (inout [String: Any]) -> Void = { _ in }
    ) throws -> ProposalViewData.Detail {
        let view = try decoded(ProposalViewData.self, from: edited(name, change))
        guard case .proposal(let detail) = view else { throw CocoaError(.coderInvalidValue) }
        return detail
    }

    private func page(
        _ name: String, _ change: (inout [String: Any]) -> Void = { _ in }
    ) throws -> ProposalPage {
        try ProposalPage(detail(name, change))
    }

    @Test func recordedProposalsCanBeDecided() throws {
        for name in ["proposal-revise", "proposal-edit", "proposal-remove", "proposal-create"] {
            let decision = try #require(try page(name).decision)
            #expect(decision.canApprove && decision.canReject && decision.blockedReason == nil, "\(name)")
        }
        let blocked = try #require(try page("proposal-blocked").decision)
        #expect(!blocked.canApprove && blocked.canReject)
        #expect(try page("proposal-decided").decision == nil)
    }

    @Test func createdWorkoutsAreShownByWeek() throws {
        guard case .create(let count, let weeks) = try page("proposal-create").changes else {
            Issue.record("Not a create")
            return
        }
        #expect(count == "2 new workouts would be added to your calendar.")
        #expect(weeks.flatMap(\.workouts).map(\.title) == ["Parity Extension Run", "Parity Extension Ride"])
        #expect(weeks.flatMap(\.workouts).allSatisfy { !$0.meta.contains("phase") })
    }

    @Test func theServersNoIsObeyed() throws {
        let decision = try #require(
            try page("proposal-revise") {
                $0["canApprove"] = false
                $0["canReject"] = false
            }.decision)
        #expect(!decision.canApprove && !decision.canReject && decision.blockedReason == nil)
    }

    @Test func aBlockerOverridesTheServersYes() throws {
        let decision = try #require(try page("proposal-revise") { $0["blockers"] = ["Something"] }.decision)
        #expect(!decision.canApprove)
    }

    @Test func anUnknownDiffCannotBeApprovedButCanBeRejected() throws {
        let page = try page("proposal-revise") { $0["diff"] = ["ok": true, "type": "something_new"] as [String: Any] }
        #expect(page.changes == .unknown)
        let decision = try #require(page.decision)
        #expect(!decision.canApprove && decision.canReject)
        #expect(decision.blockedReason == ProposalPage.unknownBlockedReason)
    }

    @Test func anUnknownStateDecodes() throws {
        let view = try decoded(ProposalViewData.self, from: Data(#"{"state":"something_new"}"#.utf8))
        #expect(view == .unknown("something_new"))
    }

    @Test func rulesWithoutAName() {
        #expect(CoachProposalText.ruleLabel("revision_unchanged") == "Workouts unchanged since proposed")
        #expect(CoachProposalText.ruleLabel("within_weekly_load") == "Within weekly load")
        #expect(CoachProposalText.ruleLabel("") == "")
    }

    @Test func notes() {
        #expect(ProposalNote.body("  \n ").note == nil)
        #expect(ProposalNote.body("  Not now \n").note == "Not now")
        #expect(ProposalNote.problem(String(repeating: "a", count: 2000) + "  ") == nil)
        // Each of these is two UTF-16 units.
        #expect(ProposalNote.problem(String(repeating: "🚲", count: 1000)) == nil)
        #expect(
            ProposalNote.problem(String(repeating: "🚲", count: 1001))
                == "The note must be at most 2000 characters.")
    }

    @Test func theBannerLinksTheFirstRevisedOrElseAddedWorkout() throws {
        let revised = "00000000-0000-4000-8000-000000000001"
        let created = "00000000-0000-4000-8000-000000000002"
        func notice(revised list: String, created other: String) throws -> CoachDoneNotice {
            let json = """
                {"id":"\(revised)","applied_revision":null,"revised":\(list),"created":\(other),"skipped":[]}
                """
            return CoachDoneNotice(approved: try decoded(ProposalApproved.self, from: Data(json.utf8)))
        }
        let both = try notice(
            revised: #"[{"workout_id":"\#(revised)","revision":2}]"#, created: #"["\#(created)"]"#)
        #expect(both.workoutID == UUID(uuidString: revised))
        #expect(both.text == "The change was applied to your plan.")
        #expect(try notice(revised: "[]", created: #"["\#(created)"]"#).workoutID == UUID(uuidString: created))
        #expect(try notice(revised: "[]", created: "[]").workoutID == nil)
    }

    private func found(_ write: ProposalWrite, status: String) throws -> ProposalWrite.Found {
        let detail = try detail("proposal-revise") { edit(&$0, "proposal") { $0["status"] = status } }
        return write.found(detail.proposal.id, in: .proposal(detail))
    }

    @Test func aLostAnswerForEveryStatus() throws {
        let applied = ProposalWrite.Found.done(CoachDoneNotice(text: CoachDoneNotice.applied))
        let rejected = ProposalWrite.Found.done(CoachDoneNotice(text: CoachDoneNotice.rejected))
        func closed(_ label: String) -> ProposalWrite.Found {
            .failed("Your decision was not saved. This proposal is now: \(label).")
        }
        let statuses: [(String, ProposalWrite.Found, ProposalWrite.Found)] = [
            ("pending", .failed(ProposalWrite.notSaved), .failed(ProposalWrite.notSaved)),
            ("applied", applied, closed("Approved and applied")),
            ("approved", applied, closed("Approved")),
            ("auto_applied", applied, closed("Applied automatically")),
            ("rejected", closed("Rejected"), rejected),
            ("failed", closed("Could not be applied"), closed("Could not be applied")),
            ("superseded", closed("Replaced by a newer proposal"), closed("Replaced by a newer proposal")),
            ("expired", closed("Expired"), closed("Expired")),
            ("something_new", closed("something_new"), closed("something_new")),
        ]
        for (status, approve, reject) in statuses {
            #expect(try found(.approve, status: status) == approve, "approve, \(status)")
            #expect(try found(.reject, status: status) == reject, "reject, \(status)")
        }
    }

    @Test func aLostAnswerWithNothingToRead() throws {
        let unsure = ProposalWrite.Found.failed(ProposalWrite.unsure)
        let detail = try detail("proposal-revise")
        #expect(ProposalWrite.approve.found(detail.proposal.id, in: nil) == unsure)
        #expect(ProposalWrite.approve.found(detail.proposal.id, in: .unknown("x")) == unsure)
        #expect(ProposalWrite.reject.found(UUID(), in: .proposal(detail)) == unsure)
    }
}
