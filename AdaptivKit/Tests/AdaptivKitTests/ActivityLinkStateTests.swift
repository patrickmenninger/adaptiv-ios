import Foundation
import Testing

@testable import AdaptivKit

/// The "Linked workout" section. The expected strings follow `link-section.tsx` and `page.tsx` by hand.
@Suite struct ActivityLinkStateTests {
    private let now = Date(timeIntervalSince1970: 1_797_955_200)  // 2026-12-22 16:00 UTC
    private let plan = "5f26c4a6-4697-4a26-90fe-5e4cc8b3991a"
    private let lift = "2118d94a-a6b4-4a2e-98f5-aea125b42862"
    private let session = "685ca086-6617-4688-94cb-bd65abfbd7bf"
    private let other = "00000000-0000-4000-8000-00000000f001"

    private func link(
        _ status: String, plan: String? = nil, session: String? = nil, origin: String = "coach",
        source: String = "garmin", score: Double? = nil, auto: Bool = false
    ) -> [String: Any] {
        var link: [String: Any] = [
            "id": other, "status": status, "link_source": "auto", "linked_by_sync": auto,
            "match_score": NSNull(), "plan": NSNull(), "session": NSNull(),
        ]
        if let score { link["match_score"] = score }
        if let plan {
            link["plan"] = ["id": plan, "title": "Easy Run", "scheduled_date": "2026-12-22", "origin": origin]
        }
        if let session {
            link["session"] = [
                "id": session, "title": "Morning Run", "started_at": "2026-12-22T10:20:00+00:00",
                "source": source,
            ]
        }
        return link
    }

    /// The run without GPS (one candidate plan, two replace options) with a link.
    private func view(
        _ link: [String: Any]? = nil, dismissed: Bool = false, replaceable: Bool = true
    ) throws -> ActivityViewData {
        try decoded(
            ActivityViewData.self,
            from: edited("activity-no-gps") {
                if let link { $0["link"] = link }
                $0["dismissed"] = dismissed
                if !replaceable { $0["replaceOptions"] = [Any]() }
            })
    }

    private func state(_ link: [String: Any]? = nil, dismissed: Bool = false) throws -> ActivityLinkState {
        ActivityLinkState(try view(link, dismissed: dismissed), now: now)
    }

    private func id(_ text: String) throws -> UUID { try #require(UUID(uuidString: text)) }

    @Test func notLinked() throws {
        let state = try state()
        #expect(state.linked == nil)
        #expect(state.notLinkedTitle == "Not linked")
        #expect(state.options.map(\.label) == ["Easy Run, Zone 2, planned 6:00 PM"])
        #expect(state.options.first?.target == .plan(try id(plan)))
        #expect(state.replaceOptions.count == 2)
        #expect(state.showsReviewActions)
        #expect(state.showsDismiss)
        #expect(!state.showsUndoDismiss)
        #expect(!state.showsRemoveRejection)
    }

    @Test func suggested() throws {
        let state = try state(link("suggested", plan: plan, score: 0.825))
        let linked = try #require(state.linked)
        #expect(linked.status == .suggested)
        #expect(linked.chip == "Suggested match")
        #expect(linked.score == "Score 83%")
        #expect(linked.title == "Easy Run")
        #expect(linked.date == "Tue 22 Dec")
        #expect(linked.destination == .plan(try id(plan)))
        #expect(!linked.isLinkedAutomatically)
        #expect(state.showsReviewActions)
        #expect(state.showsDismiss)
    }

    @Test func confirmedPrefersTheSession() throws {
        let state = try state(link("confirmed", plan: plan, session: session, score: 0.9, auto: true))
        let linked = try #require(state.linked)
        #expect(linked.chip == "Confirmed")
        #expect(linked.score == nil)
        #expect(linked.title == "Morning Run")
        #expect(linked.date == "Tue, Dec 22 · 5:20 AM")
        #expect(linked.destination == .session(try id(session)))
        #expect(linked.isLinkedAutomatically)
        #expect(
            linked.unlinkExplanation
                == "Unlink returns Easy Run to planned. Garmin won't complete it again on its own.")
        #expect(!state.showsReviewActions)
    }

    @Test func unlinkExplanationsOfTheOtherLinks() throws {
        let logged = try #require(try state(link("confirmed", session: session, source: "logged")).linked)
        #expect(!logged.isLinkedAutomatically)
        #expect(
            logged.unlinkExplanation
                == "Remove the link between this activity and the workout? Both stay; only the link is deleted.")
        let added = try #require(try state(link("confirmed", plan: plan, session: session, origin: "garmin")).linked)
        #expect(
            added.unlinkExplanation
                == "Unlink removes the workout added from this activity (Easy Run). "
                + "If it replaced a planned workout, that one comes back to planned.")
    }

    @Test func rejected() throws {
        let state = try state(link("rejected", plan: plan))
        #expect(state.linked == nil)
        #expect(state.notLinkedTitle == "Not linked (suggestion rejected)")
        #expect(state.showsRemoveRejection)
        #expect(state.showsReviewActions)
        #expect(state.showsDismiss)
    }

    @Test func dismissed() throws {
        let state = try state(link("rejected"), dismissed: true)
        #expect(state.notLinkedTitle == "Not linked (marked as not a workout)")
        #expect(state.showsUndoDismiss)
        #expect(!state.showsDismiss)
        #expect(!state.showsRemoveRejection)
        #expect(state.showsReviewActions)
    }

    @Test func unknownStatusOffersNothing() throws {
        for given in [link("archived", plan: plan, score: 0.5), link("archived")] {
            let state = try state(given)
            let linked = try #require(state.linked)
            #expect(linked.status == .unknown)
            #expect(linked.chip == "Unknown link status")
            #expect(linked.score == nil)
            #expect(!state.showsReviewActions)
            #expect(!state.showsUndoDismiss)
            #expect(!state.showsRemoveRejection)
        }
    }

    @Test func sessionOptionsComeFirst() throws {
        let state = ActivityLinkState(try decodeFixture(ActivityViewData.self, "activity-gps"), now: now)
        #expect(state.options.map(\.label) == ["Run Intervals, 6 x 800 m, logged 6:00 PM"])
        #expect(state.options.first?.target == .session(try id(session)))
    }

    private func took(_ action: ActivityLinkAction, _ before: ActivityViewData, _ after: ActivityViewData) -> Bool {
        action.tookEffect(before: before, after: after)
    }

    @Test func confirmAndReject() throws {
        let before = try view(link("suggested", plan: plan))
        let completed = try view(link("confirmed", plan: plan, session: session))
        #expect(took(.confirm, before, completed))
        #expect(!took(.confirm, before, before))
        #expect(!took(.confirm, before, try view(link("confirmed", plan: lift))))
        #expect(!took(.confirm, before, try view()))

        let ofSession = try view(link("suggested", session: session, source: "logged"))
        #expect(took(.confirm, ofSession, try view(link("confirmed", session: session))))
        #expect(!took(.confirm, ofSession, try view(link("confirmed", session: other))))

        #expect(took(.reject, before, try view(link("rejected", plan: plan))))
        #expect(!took(.reject, before, before))
        #expect(!took(.reject, before, try view()))
        #expect(took(.reject, try view(link("suggested", session: session)), try view()))
    }

    @Test func linkAndUnlink() throws {
        let unlinked = try view()
        let completed = try view(link("confirmed", plan: plan, session: session))
        let planTarget = ActivityLinkAction.link(.plan(try id(plan)))
        #expect(took(planTarget, unlinked, completed))
        #expect(!took(planTarget, unlinked, unlinked))
        #expect(!took(planTarget, unlinked, try view(link("suggested", plan: plan))))
        #expect(took(.link(.session(try id(session))), unlinked, completed))
        #expect(!took(.link(.session(try id(other))), unlinked, completed))

        #expect(took(.unlink, completed, unlinked))
        #expect(took(.unlink, completed, try view(link("rejected", plan: plan))))
        #expect(!took(.unlink, completed, completed))
    }

    @Test func addAndReplace() throws {
        let unlinked = try view()
        let added = try view(link("confirmed", plan: other, session: session, origin: "garmin"))
        #expect(took(.add, unlinked, added))
        #expect(!took(.add, unlinked, unlinked))
        #expect(!took(.add, unlinked, try view(link("confirmed", plan: plan, session: session))))

        let replace = ActivityLinkAction.replace(planId: try id(lift))
        let replaced = try view(
            link("confirmed", plan: other, session: session, origin: "garmin"), replaceable: false)
        #expect(took(replace, unlinked, replaced))
        #expect(!took(replace, unlinked, unlinked))
        // Added already: nothing was replaced.
        #expect(!took(replace, unlinked, added))
    }

    @Test func dismissUndoAndRemoveRejection() throws {
        let unlinked = try view()
        let dismissed = try view(link("rejected"), dismissed: true)
        let rejected = try view(link("rejected", plan: plan))
        #expect(took(.dismiss, unlinked, dismissed))
        #expect(!took(.dismiss, unlinked, unlinked))
        #expect(took(.undoDismiss, dismissed, unlinked))
        #expect(!took(.undoDismiss, dismissed, dismissed))
        #expect(took(.removeRejection, rejected, unlinked))
        #expect(!took(.removeRejection, rejected, rejected))
    }
}
