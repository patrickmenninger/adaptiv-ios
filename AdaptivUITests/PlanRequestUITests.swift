import XCTest

/// The goal page's plan: the card and its overview, cancelling it, a waiting request and the coach's
/// questions. The rules are tested in AdaptivKit.
final class PlanRequestUITests: UITestCase {
    private static let demoId = "0de0c0de-0000-4000-8000-000000000001"
    private static let planId = "0de0c0de-0000-4000-8000-0000000000c1"
    private static let gravelId = "5eed0000-0000-4000-8000-000000000010"
    private static let requestId = "5eed0000-0000-4000-8000-000000000090"

    private var notice: XCUIElement { app.staticTexts[AccessibilityID.goalNotice] }

    private func tap(_ identifier: String) {
        let button = app.buttons[identifier]
        reveal(button)
        button.tap()
    }

    private func openGoal(_ id: String) {
        signInToHome()
        openTab("Goals")
        let row = app.buttons[AccessibilityID.goalRow(id)]
        require(row, "the goal list")
        reveal(row)
        row.tap()
        require(app.navigationBars["Goal"], "goal page")
    }

    private func requireNotice(_ text: String) {
        require(notice, "what happened")
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: notice)
        XCTAssertEqual(XCTWaiter().wait(for: [expected], timeout: Self.timeout), .completed, notice.label)
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testPlanCardAndCancel() throws {
        try launch(.normal)
        openGoal(Self.demoId)
        let overview = app.buttons[AccessibilityID.planOverview]
        reveal(overview)
        require(element(containing: "Week 13 of 22"), "where the plan stands")
        snap("190-plan-card")
        overview.tap()
        let principle = element(containing: "Keep easy days easy.")
        reveal(principle)
        snap("191-plan-overview")

        tap(AccessibilityID.planCancel)
        let confirm = app.buttons[AccessibilityID.planCancelConfirm]
        require(confirm, "the sheet")
        require(element(containing: "19 upcoming coach workouts will be marked skipped."), "what happens")
        snap("192-plan-cancel")
        confirm.tap()
        requireGone(confirm, "the sheet")
        reveal(notice)
        requireNotice("Plan cancelled. 2 upcoming coach workouts were marked skipped.")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/plans/\(Self.planId)/cancel"])
        XCTAssertTrue(try body(writes[0])["reason"] is NSNull, "a blank reason is none")
    }

    func testWaitingRequest() throws {
        try launch(.normal)
        openGoal(Self.gravelId)
        let retry = app.buttons[AccessibilityID.planRetry]
        reveal(retry)
        require(element(containing: "Your coach hasn't started on this request."), "how it stands")
        snap("193-plan-request-waiting")
        retry.tap()
        reveal(notice)
        requireNotice("Your coach is starting.")
        tap(AccessibilityID.planCancelRequest)
        reveal(notice)
        requireNotice("Request cancelled.")
        XCTAssertEqual(
            try recordedWrites().map(\.path),
            ["/v1/plan-requests/\(Self.requestId)/retry", "/v1/plan-requests/\(Self.requestId)/cancel"])
    }

    func testQuestions() throws {
        try launch(.normal)
        openGoal(Self.demoId)
        tap(AccessibilityID.planStart)
        let name = app.textFields[AccessibilityID.planField("event_name")]
        require(name, "the questions")
        snap("194-plan-questions")
        tap(AccessibilityID.planNext)
        require(element(containing: "Please fill out this field."), "validation")
        snap("195-plan-questions-invalid")
        XCTAssertEqual(try recordedWrites().count, 0)

        reveal(name)
        focus(name)
        name.typeText("Test race\n")
        tap(AccessibilityID.planNext)
        require(element(containing: "Step 2 of 4"), "the second step")
        snap("196-plan-questions-schedule")
        tap(AccessibilityID.planNext)
        require(element(containing: "Step 3 of 4"), "the third step")
        tap(AccessibilityID.planNext)
        require(element(containing: "Step 4 of 4"), "the last step")
        tap(AccessibilityID.planSend)
        require(notice, "back on the goal")
        requireNotice("Your coach is starting.")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/goals/\(Self.demoId)/plan-requests/create"])
        let answers = try XCTUnwrap(try body(writes[0])["answers"] as? [String: String])
        XCTAssertEqual(
            answers, ["target_mode": "event", "event_name": "Test race", "event_date": "2027-03-01"])
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openGoal(Self.demoId)
        let overview = app.buttons[AccessibilityID.planOverview]
        reveal(overview)
        snap("197-plan-card-large-text")
        // Out from under the tab bar, which would take the tap.
        drag(up: true)
        tap(AccessibilityID.planStart)
        require(app.textFields[AccessibilityID.planField("event_name")], "the questions")
        snap("198-plan-questions-large-text")
    }
}
