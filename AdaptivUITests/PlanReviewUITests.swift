import XCTest

/// The review of a proposed plan: its weeks, the choices and the three decisions. The rules are tested
/// in AdaptivKit.
final class PlanReviewUITests: UITestCase {
    private static let goalId = "5eed0000-0000-4000-8000-000000000011"
    private static let proposalId = "5eed0000-0000-4000-8000-000000000700"
    private static let keptId = "482692a5-94f2-48b4-a537-ddef0ae8f5e6"
    private static let replacedId = "5eed0000-0000-4000-8000-000000000030"

    private var accept: XCUIElement { app.buttons[AccessibilityID.planReviewAccept] }
    private var notice: XCUIElement { app.staticTexts[AccessibilityID.goalNotice] }

    private func openReview(largeText: Bool = false, routes: [UITestRoute] = []) throws {
        try launch(.normal, largeText: largeText, routes: routes)
        signInToHome()
        openTab("Goals")
        let row = app.buttons[AccessibilityID.goalRow(Self.goalId)]
        require(row, "the goal list")
        reveal(row)
        row.tap()
        let review = app.buttons[AccessibilityID.planReview]
        reveal(review)
        review.tap()
        require(element(containing: "Nothing changes until you accept it."), "the review")
    }

    /// The page is lazy: what is further down does not exist until it is scrolled to.
    private func find(
        _ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        for _ in 0..<40 {
            if element.exists && element.isHittable { return }
            drag(up: true)
        }
        XCTFail("Missing: \(what)", file: file, line: line)
    }

    private func requireDecided(_ text: String) {
        require(notice, "back on the goal")
        reveal(notice)
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: notice)
        XCTAssertEqual(XCTWaiter().wait(for: [expected], timeout: Self.timeout), .completed, notice.label)
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testReviewAndAccept() throws {
        try openReview()
        require(element(containing: "Fictional new plan."), "the rationale")
        snap("200-plan-review-top")

        let milestone = app.switches[AccessibilityID.planMilestone(0)]
        find(milestone, "the milestone")
        // The switch itself is at the row's end.
        milestone.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        require(element(containing: "Race · Removed"), "the milestone left out")
        snap("201-plan-review-milestone")

        let replace = app.buttons[AccessibilityID.planConflict(Self.replacedId, replace: true)]
        find(replace, "the second conflict")
        replace.tap()
        XCTAssertTrue(replace.isSelected)
        snap("202-plan-review-conflicts")

        let first = app.buttons[AccessibilityID.planWeek("2026-12-21")]
        find(first, "the first week")
        find(element(containing: "HR Zone: 2"), "the run's step")
        snap("203-plan-review-week")
        let second = app.buttons[AccessibilityID.planWeek("2026-12-28")]
        find(second, "the second week")
        second.tap()
        find(element(containing: "5 reps @ 80 kg"), "the lift's set")
        snap("204-plan-review-lift")

        find(accept, "Accept plan")
        accept.tap()
        requireDecided("Plan accepted. Its phases, milestones and workouts are on your calendar.")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/plan-proposals/\(Self.proposalId)/apply"])
        let sent = try body(writes[0])
        let milestones = try XCTUnwrap(sent["milestones"] as? [[String: Any]])
        XCTAssertEqual(milestones.count, 1)
        XCTAssertEqual(milestones.first?["keep"] as? Bool, false)
        XCTAssertNil(milestones.first?["date"])
        let conflicts = try XCTUnwrap(sent["conflicts"] as? [[String: String]])
        XCTAssertEqual(
            conflicts,
            [
                ["planned_workout_id": Self.keptId, "action": "keep"],
                ["planned_workout_id": Self.replacedId, "action": "replace"],
            ])
    }

    func testRequestChanges() throws {
        try openReview()
        let send = app.buttons[AccessibilityID.planRequestChanges]
        find(send, "Request changes")
        send.tap()
        let error = app.staticTexts[AccessibilityID.planReviewError]
        find(error, "what is wrong")
        XCTAssertEqual(error.label, "Describe what you would like changed.")
        snap("205-plan-review-feedback-missing")
        XCTAssertEqual(try recordedWrites().count, 0)

        let field = app.descendants(matching: .any)[AccessibilityID.planFeedback].firstMatch
        reveal(field)
        focus(field)
        field.typeText("Less running")
        app.buttons["Done"].firstMatch.tap()
        find(send, "Request changes")
        send.tap()
        requireDecided("Changes requested. Your coach will build a new plan on the next run.")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/plan-proposals/\(Self.proposalId)/request-changes"])
        XCTAssertEqual(try body(writes[0])["feedback"] as? String, "Less running")
    }

    func testReject() throws {
        try openReview()
        let reject = app.buttons[AccessibilityID.planReject]
        find(reject, "Reject plan")
        snap("206-plan-review-decisions")
        reject.tap()
        requireDecided("Plan rejected.")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/plan-proposals/\(Self.proposalId)/reject"])
        XCTAssertTrue(try body(writes[0])["note"] is NSNull, "a blank note is none")
    }

    func testStalePlan() throws {
        let stale = try changedAnswer("plan-review-stale") { _ in }
        try openReview(routes: [UITestRoute("GET /v1/views/goals/*/plan/*", body: stale)])
        require(element(containing: "which is no longer in the future"), "why")
        snap("207-plan-review-stale")
        // Accept stands just above, and cannot be tapped.
        find(app.buttons[AccessibilityID.planRequestChanges], "Request changes")
        require(accept, "Accept plan")
        XCTAssertFalse(accept.isEnabled)
        find(app.buttons[AccessibilityID.planReject], "Reject plan")
        snap("208-plan-review-stale-decisions")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try openReview(largeText: true)
        snap("209-plan-review-large-text")
        find(app.switches[AccessibilityID.planMilestone(0)], "the milestone")
        snap("210-plan-review-milestone-large-text")
        find(app.buttons[AccessibilityID.planWeek("2026-12-21")], "the first week")
        find(element(containing: "HR Zone: 2"), "the run's step")
        snap("211-plan-review-week-large-text")
    }
}
