import Foundation
import Testing

@testable import AdaptivKit

/// The proposal page against what the web app's own page says (`proposal-expected.json`).
struct ProposalParityTests {
    struct Expected: Decodable {
        struct Case: Decodable {
            let name: String
            /// A recorded answer, or else `view`.
            let fixture: String?
            let view: ProposalViewData?
            let lines: [String]
        }
        let cases: [Case]
    }

    /// The page's lines, block by block, in the order of the screen.
    private func lines(_ page: ProposalPage) -> [String] {
        var lines = [page.title, page.classification + page.status + page.proposed]
        if let notice = page.blockerNotice { lines.append("\(notice.blocker) \(notice.consequence)") }
        lines += [ProposalPage.rationaleTitle, page.rationale, ProposalPage.policyTitle]
        if page.isPending { lines.append(ProposalPage.policyHint) }
        lines.append("\(ProposalPage.policyIntro)\(page.classification).")
        if page.rules.isEmpty { lines.append(ProposalPage.noRulesText) }
        for rule in page.rules { lines += ["\(rule.outcome): \(rule.label)", rule.reason] }
        if let changes = page.changes { lines += [page.changesTitle] + self.lines(changes) }
        if let decision = page.decision {
            lines += [ProposalPage.decisionTitle, ProposalPage.decisionHint]
            if let reason = decision.blockedReason { lines.append(reason) }
            lines += [
                ProposalPage.approveLabel, ProposalPage.rejectTitle, ProposalPage.noteLabel, ProposalPage.rejectLabel,
            ]
        }
        if let outcome = page.outcome {
            lines += [ProposalPage.outcomeTitle, outcome.status + (outcome.time ?? "")]
            if let note = outcome.note { lines.append("Note: \(note)") }
            if let revision = outcome.revision { lines.append(revision) }
            lines += outcome.workouts.map(\.title)
        }
        return lines
    }

    private func lines(_ changes: ProposalPage.Changes) -> [String] {
        switch changes {
        case .invalid(let text):
            return [text]
        case .revise(let items):
            return items.flatMap { item -> [String] in
                var lines = [item.title, item.date]
                if item.showsNoChange { lines.append(ProposalPage.noChangeText) }
                for change in item.changes {
                    lines += [change.label, "Before: \(change.before)", "After: \(change.after)"]
                }
                if let replacement = item.replacement {
                    lines.append("Before")
                    lines += replacement.before.isEmpty ? [ProposalPage.nothingPlannedText] : replacement.before
                    lines.append("After")
                    lines += replacement.after.isEmpty ? [ProposalPage.nothingPlannedText] : replacement.after
                }
                return lines
            }
        case .remove(let removal):
            return [
                removal.title, removal.detail, ProposalPage.coachReasonLabel + removal.reason, ProposalPage.removeHint,
                ProposalPage.viewWorkoutLink,
            ]
        case .create(let count, _):
            // The weeks are compared by `PlanReviewParityTests`.
            return [count, "[weeks]"]
        case .unknown:
            return [ProposalPage.unknownChangesText]
        }
    }

    @Test func saysWhatTheWebPageSays() throws {
        let expected = try decodeFixture(Expected.self, "proposal-expected")
        #expect(expected.cases.count == 16)
        for item in expected.cases {
            let view: ProposalViewData
            if let fixture = item.fixture {
                view = try decodeFixture(ProposalViewData.self, fixture)
            } else {
                view = try #require(item.view)
            }
            guard case .proposal(let detail) = view else {
                Issue.record("\(item.name) is not a proposal")
                continue
            }
            #expect(lines(ProposalPage(detail)) == item.lines, "\(item.name)")
        }
    }
}
