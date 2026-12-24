import Foundation
import Testing

@testable import AdaptivKit

/// The goal list, detail, the edit form and lost writes, on the recorded answers and on copies of
/// them with values changed.

private let demo = UUID(uuidString: "0de0c0de-0000-4000-8000-000000000001")!
private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

private func detail(_ name: String, _ change: (inout [String: Any]) -> Void = { _ in }) throws -> GoalViewData {
    try decoded(GoalViewData.self, from: edited(name, change))
}

private func editForm(_ view: GoalViewData) throws -> GoalForm {
    try #require(GoalForm(view.goal, weightUnit: view.units.weight, distanceUnit: view.units.distance))
}

@Suite struct GoalListPageTests {
    @Test func sectionsAndCards() throws {
        let page = GoalListPage(try decodeFixture(GoalsViewData.self, "goals"))
        #expect(page.sections.map(\.title) == ["Primary", "Active"])
        #expect(page.sections[1].rows.map(\.name) == ["Parity Autumn 10k", "Parity Spring Half", "Parity Gravel Century"])
        #expect(page.closedTitle == "Completed & archived (1)")
        let row = try #require(page.sections[0].rows.first)
        #expect(row.typeLabel == "Half Ironman" && row.days == "68" && row.daysUnit == "days to go")
        #expect(row.meta == "Mon, Mar 1, 2027 · 1/4 milestones passed")
        #expect(row.statusLabel == "Active" && row.roleLabel == "Primary")
        let closed = try #require(page.closed.first)
        #expect(closed.daysUnit == "days ago" && closed.days == "30" && closed.role == .secondary)
    }

    @Test func upcomingPrimaryPausedAndNoDate() throws {
        let data = try edited("goals") { object in
            editEach(&object, "goals") {
                switch $0["name"] as? String {
                case "Parity Autumn 10k":
                    $0["priority"] = "primary"
                    $0["start_date"] = "2027-03-02"
                case "Parity Spring Half":
                    $0["status"] = "paused"
                    $0["target_date"] = NSNull()
                case "Parity Gravel Century":
                    $0["status"] = "someday"
                    $0["goal_type"] = "triathlon_relay"
                default: break
                }
            }
        }
        let page = GoalListPage(try decoded(GoalsViewData.self, from: data))
        #expect(page.sections.map(\.title) == ["Primary", "Next primary", "Paused", "Other"])
        #expect(page.sections[1].rows[0].meta.hasPrefix("Starts Tue, Mar 2, 2027 · Tue, Mar 23, 2027"))
        #expect(page.sections[1].rows[0].roleLabel == "Next primary")
        #expect(page.sections[2].rows[0].meta == "No target date" && page.sections[2].rows[0].days == nil)
        #expect(page.sections[3].rows[0].typeLabel == "triathlon_relay")
    }

    @Test func empty() throws {
        let data = try edited("goals") { $0["goals"] = [Any]() }
        #expect(GoalListPage(try decoded(GoalsViewData.self, from: data)).isEmpty)
    }
}

@Suite struct GoalPageTests {
    @Test func primaryGoal() throws {
        let page = GoalPage(try detail("goal-with-plan"))
        #expect(page.typeLabel == "Half Ironman" && page.roleLabel == "Primary" && page.statusLabel == "Active")
        #expect(page.startDate == nil && page.targetDate == "Mon, Mar 1, 2027")
        #expect(page.days == "68" && page.daysUnit == "days to go" && page.passedText == "1/4 passed")
        #expect(page.targetLines == ["Target finish time: 5:40:00"])
        #expect(page.actions.map(\.label) == ["Pause", "Complete"])
        #expect(page.canArchive && !page.canMakePrimary && page.canEdit && page.primaryWarning == nil)
        #expect(page.milestones[0].detail == "Wed, Dec 2, 2026 • Milestone")
    }

    @Test func secondaryGoalWarnsBeforeBecomingPrimary() throws {
        let page = GoalPage(try detail("goal-with-request"))
        #expect(page.roleLabel == nil && page.canMakePrimary && page.passedText == nil)
        #expect(
            page.primaryWarning
                == "Half Ironman has an active plan. Its weekly reviews stop while this goal is primary.")
        #expect(GoalPage.madePrimary(startsLater: nil) == "This is now your primary goal.")
        #expect(
            GoalPage.madePrimary(startsLater: day("2027-03-02")) == "This becomes your primary goal on Tue, Mar 2, 2027.")
        #expect(GoalPage.statusChanged("paused") == "Goal is now paused.")
    }

    private func page(status: String) throws -> GoalPage {
        GoalPage(try detail("goal-with-review") { edit(&$0, "goal") { $0["status"] = status } })
    }

    @Test func actionsByStatus() throws {
        #expect(try page(status: "paused").actions.map(\.label) == ["Resume", "Complete"])
        #expect(try page(status: "completed").actions.map(\.label) == ["Reopen"])
        #expect(try page(status: "completed").canArchive)
        let archived = try page(status: "archived")
        #expect(archived.isArchived && archived.actions.isEmpty && !archived.canArchive && !archived.canEdit)
        let unknown = try page(status: "someday")
        #expect(unknown.actions.isEmpty && !unknown.canEdit && !unknown.isArchived && !unknown.canMakePrimary)
    }

    @Test func nullAndUnknownValues() throws {
        let view = try detail("goal-with-review") { object in
            edit(&object, "goal") {
                $0["target_date"] = NSNull()
                $0["notes"] = NSNull()
                $0["goal_type"] = "triathlon_relay"
                $0["target_metrics"] = [String: Any]()
                editEach(&$0, "goal_milestones") { $0["kind"] = "camp" }
            }
            edit(&object, "progress") { $0["daysToTarget"] = NSNull() }
        }
        let page = GoalPage(view)
        #expect(page.targetDate == "Not set" && page.days == nil && page.notes == nil && page.targetLines.isEmpty)
        #expect(!page.canEdit && !page.milestones[0].canEdit)
        #expect(page.milestones[0].detail.hasSuffix("• Camp"))
        #expect(GoalForm(view.goal, weightUnit: .kg, distanceUnit: .km) == nil)
        #expect(MilestoneForm(view.goal.milestones[0]) == nil)
    }

    @Test func unknownDistanceOrPriorityCannotBeEdited() throws {
        let distance = try detail("goal-with-review") { object in
            edit(&object, "goal") { $0["target_metrics"] = ["distance": "15k"] }
        }
        #expect(!GoalPage(distance).canEdit)
        let priority = try detail("goal-with-review") { edit(&$0, "goal") { $0["priority"] = "tertiary" } }
        #expect(!GoalPage(priority).canEdit)
    }
}

@Suite struct GoalEditTests {
    /// Saving without a change sends what is stored, whatever the units show.
    @Test func unchangedNumbersRoundTrip() throws {
        let view = try detail("goal-with-review") { object in
            object["units"] = ["weight": "lb", "distance": "mi"]
            edit(&object, "goal") {
                $0["goal_type"] = "cycling_event"
                $0["target_metrics"] = ["distance_km": 100, "target_finish_time_s": 90]
            }
        }
        var filled = try editForm(view)
        #expect(filled.distanceText == "62.14" && filled.finishTime == "0:01:30")
        let context = GoalFormContext(view)
        #expect(filled.body(context)?.target == .cyclingEvent(distanceKm: 100, finishTimeS: 90))
        filled.distanceText = "62"
        #expect(filled.body(context)?.target == .cyclingEvent(distanceKm: 99.779, finishTimeS: 90))
    }

    @Test func storedLiftsKeepTheirWeightsAndNoneIsDropped() throws {
        let lifts: [[String: Any]] = (1...7).map {
            ["exercise_name": "Lift \($0)", "weight_kg": 100.01, "reps": $0]
        }
        let view = try detail("goal-with-review") { object in
            object["units"] = ["weight": "lb", "distance": "km"]
            edit(&object, "goal") {
                $0["goal_type"] = "strength"
                $0["target_metrics"] = ["lifts": lifts]
            }
        }
        var filled = try editForm(view)
        #expect(filled.lifts.count == 7 && filled.lifts[0].weight == "220.5")
        let context = GoalFormContext(view)
        #expect(filled.body(context)?.target == .strength(lifts: view.goal.targetMetrics.lifts))
        filled.lifts[0].weight = "225"
        guard case .strength(let sent) = filled.body(context)?.target else {
            Issue.record("No lifts")
            return
        }
        #expect(sent?.map(\.weightKg).prefix(2) == [102.06, 100.01])
    }

    @Test func savingWithoutAChangeHoldsWhatIsStored() throws {
        for name in ["goal-with-plan", "goal-with-request"] {
            let view = try detail(name)
            let body = try #require(try editForm(view).body(GoalFormContext(view)))
            #expect(GoalSaves.update(body, loadedAt: view.goal.updatedAt, stored: view.goal) == .saved, "\(name)")
        }
    }

    /// As in the web app, whose select always holds a distance: a 5K / 10K goal stored without one gets 5K.
    @Test func aMissingRaceDistanceIsSentAsFiveK() throws {
        let view = try detail("goal-with-review")
        #expect(try editForm(view).body(GoalFormContext(view))?.target == .fiveToTenK(distance: .fiveK, finishTimeS: 2700))
    }

    @Test func lostUpdate() throws {
        let view = try detail("goal-with-plan")
        var filled = try editForm(view)
        filled.name = "Renamed"
        let body = try #require(filled.body(GoalFormContext(view)))
        let loadedAt = view.goal.updatedAt
        #expect(GoalSaves.update(body, loadedAt: loadedAt, stored: view.goal) == .notSaved)
        let other = try detail("goal-with-plan") { edit(&$0, "goal") { $0["updated_at"] = "2027-01-01T00:00:00+00:00" } }
        #expect(GoalSaves.update(body, loadedAt: loadedAt, stored: other.goal) == .outdated)
        let saved = try detail("goal-with-plan") { edit(&$0, "goal") { $0["name"] = "Renamed" } }
        #expect(GoalSaves.update(body, loadedAt: loadedAt, stored: saved.goal) == .saved)
    }

    @Test func lostCreate() throws {
        let view = try decodeFixture(GoalsViewData.self, "goals")
        let body = GoalBody(
            name: "Half Ironman", priority: .primary, targetDate: day("2027-03-01"),
            target: .halfIronman(finishTimeS: nil))
        #expect(GoalSaves.created(body, existing: [], in: view) == demo)
        #expect(GoalSaves.created(body, existing: [demo], in: view) == nil)
    }

    @Test func lostGoalWrites() throws {
        let view = try detail("goal-with-plan")
        #expect(GoalWrite.status(.active).tookEffect(in: view))
        #expect(!GoalWrite.status(.paused).tookEffect(in: view))
        #expect(GoalWrite.makePrimary.tookEffect(in: view))
        #expect(!GoalWrite.makePrimary.tookEffect(in: try detail("goal-with-request")))
        let first = view.goal.milestones[0]
        let same = try #require(MilestoneForm(first)?.body(goalTargetDate: view.goal.targetDate))
        #expect(GoalWrite.createMilestone(same, existing: []).tookEffect(in: view))
        #expect(!GoalWrite.createMilestone(same, existing: [first.id]).tookEffect(in: view))
        #expect(GoalWrite.updateMilestone(first.id, same).tookEffect(in: view))
        #expect(!GoalWrite.updateMilestone(UUID(), same).tookEffect(in: view))
        #expect(!GoalWrite.deleteMilestone(first.id).tookEffect(in: view))
        #expect(GoalWrite.deleteMilestone(UUID()).tookEffect(in: view))
    }
}
