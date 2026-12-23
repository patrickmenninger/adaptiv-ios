import Foundation
import Testing

@testable import AdaptivKit

/// The Coach page, a review, the memory page and a lost delete, from the recorded answers.
struct CoachPagesTests {
    private func coach(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> CoachPage {
        CoachPage(try decoded(CoachViewData.self, from: edited("coach", change)))
    }

    private func id(_ suffix: String) throws -> UUID {
        try #require(UUID(uuidString: "5eed0000-0000-4000-8000-000000000\(suffix)"))
    }

    @Test func recordedPage() throws {
        let page = try coach()
        #expect(page.status?.text == "Weekly AI review is off.")
        #expect(page.status?.link == .init(title: "Turn it on in Settings", target: .settings))
        #expect(page.pending.count == 15)
        #expect(page.decided.count == 9)

        let plan = try #require(page.pending.first { $0.id == (try? id("700")) })
        #expect(plan.title == "New plan")
        #expect(plan.subject == "A new training plan")
        #expect(plan.classification == "Major" && !plan.isMinor)
        #expect(plan.blocked == nil)
        #expect(plan.linkTitle == "Review the plan")
        #expect(plan.target == .planReview(goalID: try id("011"), proposalID: try id("700")))

        let blocked = try #require(page.pending.first { $0.id == (try? id("609")) })
        #expect(blocked.title == "Move a workout")
        #expect(blocked.subject == "Parity Target Strength · 26 Dec 2026")
        #expect(
            blocked.blocked
                == "Can't be approved: A targeted workout changed since the coach proposed this. You can reject it.")
        #expect(blocked.linkTitle == "Review and reject")
        #expect(blocked.target == .proposal(try id("609")))

        let rejected = try #require(page.decided.first { $0.id == (try? id("613")) })
        #expect(rejected.status == "Rejected")
        #expect(rejected.time == "· 23 Dec 2026, 2:10 AM")
        #expect(rejected.note == "Note: Fictional: I want to keep it.")
        #expect(rejected.workouts.map(\.title) == ["Parity Target Second · 29 Dec 2026"])
        let applied = try #require(page.decided.first { $0.id == (try? id("611")) })
        #expect(applied.status == "Approved and applied")
        #expect(applied.workouts.count == 1)

        let latest = try #require(page.latest)
        #expect(latest.reportID == (try id("071")))
        #expect(latest.covers == "Covers 17 Dec 2026 to 23 Dec 2026 · written 23 Dec 2026 (America/New_York)")
        #expect(latest.recommendations.other.map(\.label) == ["Important", "Caution"])
        #expect(latest.recommendations.other.map(\.link?.title) == ["View the session", "View the workout"])
        #expect(latest.recommendations.eating.map(\.title) == ["Fuel the long ride"])

        #expect(page.earlier.map(\.id) == [try id("070")])
        #expect(page.olderCursor == nil)
    }

    @Test func everyPausedReason() throws {
        let cases: [(String, String, CoachPage.Status.Target?)] = [
            ("not_enabled", "Weekly AI review is off.", .settings),
            (
                "no_primary_goal", "No primary goal. Weekly reviews run only for an active plan on your primary goal.",
                .goals
            ),
            (
                "no_active_plan",
                "No active plan. Weekly reviews run only while your primary goal, Half Ironman, has an accepted plan.",
                .goal(try #require(UUID(uuidString: "0de0c0de-0000-4000-8000-000000000001")))
            ),
            ("no_planned_ahead", "Nothing is planned in the next two weeks.", nil),
            ("nothing_to_review", "Nothing was planned or done in the last 7 days, so there is nothing to review yet.", nil),
        ]
        for (reason, text, target) in cases {
            let status = try #require(try coach { $0["weeklyReason"] = reason }.status)
            #expect(status.text == text)
            #expect(status.link?.target == target)
        }
        #expect(try coach { $0["weeklyReason"] = NSNull() }.status == nil)
        #expect(try coach { $0["weeklyReason"] = "already_reviewed" }.status == nil)
        let unknown = try #require(try coach { $0["weeklyReason"] = "on_holiday" }.status)
        #expect(unknown.text == nil && unknown.link == nil)

        let noPrimary = try coach {
            $0["weeklyReason"] = "no_active_plan"
            $0["primary"] = NSNull()
        }.status
        #expect(
            noPrimary?.text == "No active plan. Weekly reviews run only while your primary goal has an accepted plan.")
        #expect(noPrimary?.link == nil)
    }

    @Test func anotherActivePlanReplacesTheReason() throws {
        for reason in ["no_active_plan", "no_primary_goal"] {
            let status = try coach {
                $0["weeklyReason"] = reason
                $0["otherActivePlan"] = ["goalId": "5eed0000-0000-4000-8000-000000000010", "goalName": "Gravel"]
            }.status
            #expect(
                status?.text
                    == "Your active plan is on Gravel, which is not your primary goal. Weekly reviews run only for your primary goal's plan."
            )
            #expect(status?.link == .init(title: "Make Gravel primary again", target: .goal(try id("010"))))
        }
    }

    @Test func nothingPendingAndNoReviews() throws {
        let page = try coach {
            $0["pending"] = [Any]()
            $0["decided"] = [Any]()
            $0["latest"] = NSNull()
            $0["earlier"] = nil
            $0["hasMoreEarlier"] = nil
        }
        #expect(page.pending.isEmpty && page.decided.isEmpty && page.latest == nil)
        #expect(page.earlier.isEmpty && page.olderCursor == nil)
    }

    @Test func olderReviewsStartAfterTheLastListed() throws {
        let page = try coach { $0["hasMoreEarlier"] = true }
        #expect(
            page.olderCursor
                == CoachReportText.cursor(generatedAt: "2026-12-16T07:40:03.375048+00:00", id: try id("070")))
    }

    @Test func unknownValuesAndOddPayloads() throws {
        let page = try coach { view in
            editFirst(&view, "pending") {
                $0["change_type"] = "teleport"
                $0["classification"] = "huge"
                $0["payload"] = [1, 2]
            }
            editFirst(&view, "decided") {
                $0["status"] = "lost"
                $0["payload"] = NSNull()
                $0["target_planned_workout_id"] = NSNull()
                $0["decided_at"] = NSNull()
                $0["decision_note"] = ""
            }
        }
        let pending = try #require(page.pending.first)
        #expect(pending.title == "teleport")
        #expect(pending.classification == "Major")
        #expect(pending.subject == "A workout that no longer exists")
        #expect(pending.target == .proposal(pending.id))
        let decided = try #require(page.decided.first)
        #expect(decided.status == "lost")
        #expect(decided.time == nil && decided.note == nil)
    }

    @Test func aPlanWithoutItsGoalOpensAsAProposal() throws {
        let page = try coach { view in
            editFirst(&view, "pending") { $0["payload"] = ["goal_id": "not-an-id"] }
        }
        let row = try #require(page.pending.first)
        #expect(row.target == .proposal(row.id))
    }

    @Test func reviewPage() throws {
        let page = CoachReportPage(try decodeFixture(ReportViewData.self, "coach-report"))
        #expect(page.blocks.first == .heading(1, [.text("Weekly review")]))
        #expect(page.blocks.contains(.code("6 x 800 m")))
        #expect(page.blocks.contains(.rule))
        #expect(!page.recommendations.isEmpty)

        let data = try edited("coach-report") { view in
            edit(&view, "report") { $0["body_md"] = " \n\t" }
            view["recommendations"] = [Any]()
        }
        let empty = CoachReportPage(try decoded(ReportViewData.self, from: data))
        #expect(empty.blocks.isEmpty && empty.recommendations.isEmpty)
    }

    @Test func runsCarryTheNestedStyles() {
        guard case .paragraph(let nodes) = ReportMarkdown.parse("a **b *c* `d`**").first else {
            Issue.record("No paragraph")
            return
        }
        let runs = MarkdownRun.runs(nodes)
        #expect(runs.map(\.text) == ["a ", "b ", "c", " ", "d"])
        #expect(runs.map(\.isBold) == [false, true, true, true, true])
        #expect(runs.map(\.isItalic) == [false, false, true, false, false])
        #expect(runs.map(\.isCode) == [false, false, false, false, true])
    }

    @Test func nextPageOfReviews() throws {
        let data = try edited("coach-reports") {
            $0["older"] = true
            $0["nextCursor"] = "next"
        }
        let view = try decoded(ReportsViewData.self, from: data)
        #expect(view.nextCursor == "next")
        let request = ViewRequest<ReportsViewData>.coachReports(before: view.nextCursor)
        #expect(request.query == [URLQueryItem(name: "before", value: "next")])
        let row = CoachReviewRow(try #require(view.rows.last), timeZone: view.timezone)
        #expect(row.covers == "Covers 10 Dec 2026 to 16 Dec 2026 · written 16 Dec 2026 (America/New_York)")
        #expect(row.summary == "Fictional short review: a steady week.")
    }

    @Test func memoryPage() throws {
        let view = try decodeFixture(MemoryViewData.self, "coach-memory")
        let page = CoachMemoryPage(view)
        #expect(page.groups.map(\.title) == ["Injuries", "How you respond to training", "Preferences"])
        #expect(page.groups[0].notes[0].meta == "Based on 13 Dec 2026 – 20 Dec 2026 · updated 23 Dec 2026")
        #expect(
            page.groups[1].notes[0].meta
                == "Based on 23 Nov 2026 – 21 Dec 2026 · updated 23 Dec 2026 · Half Ironman")
        #expect(page.groups[2].notes[0].meta == "updated 23 Dec 2026")
        #expect(page.retiredTitle == "No longer used (1)")
        #expect(page.retired[0].retiredReason == "No longer used: No longer true (fictional).")

        let without = CoachMemoryPage(view, hiding: [try id("081"), try id("083")])
        #expect(without.groups.count == 2 && without.retired.isEmpty)
    }

    @Test func memoryNotesWithUnknownValues() throws {
        let data = try edited("coach-memory") { view in
            editFirst(&view, "notes") {
                $0["category"] = "mood"
                $0["evidence_to"] = NSNull()
            }
        }
        let page = CoachMemoryPage(try decoded(MemoryViewData.self, from: data))
        #expect(page.groups.last?.title == "Other")
        #expect(page.groups.last?.notes[0].meta.hasPrefix("Based on 23 Nov 2026 · updated") == true)
    }

    @Test func lostDeleteIsDecidedByReadingAgain() throws {
        let memory = try decodeFixture(MemoryViewData.self, "coach-memory")
        let there = try id("081")
        let gone = try id("999")
        let lost = WriteFailure.uncertain(nil)
        #expect(CoachMemoryDelete.outcome(of: lost, note: gone, memory: memory) == .deleted)
        #expect(
            CoachMemoryDelete.outcome(of: lost, note: there, memory: memory)
                == .failed(CoachMemoryDelete.failedText))
        #expect(
            CoachMemoryDelete.outcome(of: lost, note: there, memory: nil) == .failed(CoachMemoryDelete.unsureText))
        #expect(CoachMemoryDelete.outcome(of: .gone, note: there, memory: nil) == .gone)
        #expect(
            CoachMemoryDelete.outcome(of: .notSent(nil), note: there, memory: nil)
                == .failed(CoachMemoryDelete.unsentText))
    }

    @Test func pendingCount() throws {
        #expect(try decodeFixture(CoachViewData.self, "coach").pending.count == 15)
        #expect(CoachPending.text(1) == "1 proposed change is waiting for you")
        #expect(CoachPending.text(15) == "15 proposed changes are waiting for you")
    }
}
