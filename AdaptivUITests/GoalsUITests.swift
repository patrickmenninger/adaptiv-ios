import XCTest

/// Goals: the list and a goal, creating, an edit that conflicts, milestones and the goal's actions.
/// The rules are tested in AdaptivKit.
final class GoalsUITests: UITestCase {
    private static let demoId = "0de0c0de-0000-4000-8000-000000000001"
    private static let gravelId = "5eed0000-0000-4000-8000-000000000010"
    private static let strengthId = "5eed0000-0000-4000-8000-000000000012"
    private static let firstMilestoneId = "4c9eb8f8-83f8-4319-b66d-5b8ada653167"

    private func row(_ id: String) -> XCUIElement { app.buttons[AccessibilityID.goalRow(id)] }
    private var nameField: XCUIElement { app.textFields[AccessibilityID.goalFormName] }
    private var notice: XCUIElement { app.staticTexts[AccessibilityID.goalNotice] }

    private func tap(_ identifier: String) {
        let button = app.buttons[identifier]
        reveal(button)
        button.tap()
    }

    private func openGoals() {
        signInToHome()
        openTab("Goals")
        require(row(Self.demoId), "the goal list")
    }

    private func openGoal(_ id: String) {
        openGoals()
        reveal(row(id))
        row(id).tap()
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

    func testListAndDetail() throws {
        try launch(.normal)
        openGoals()
        require(element(containing: "1/4 milestones passed"), "milestones on the card")
        snap("170-goals-list")
        tap(AccessibilityID.goalsClosed)
        reveal(row(Self.strengthId))
        snap("171-goals-closed")

        reveal(row(Self.demoId))
        row(Self.demoId).tap()
        require(element(containing: "Target finish time: 5:40:00"), "targets")
        snap("172-goal-detail")
        reveal(app.buttons[AccessibilityID.milestoneAdd])
        require(element(containing: "Olympic-distance tune-up race"), "milestones")
        snap("173-goal-milestones")
    }

    func testCreate() throws {
        try launch(.normal)
        openGoals()
        tap(AccessibilityID.goalNew)
        require(nameField, "the form")
        tap(AccessibilityID.goalFormSave)
        require(element(containing: "Name is required"), "validation")
        snap("174-goal-new-invalid")
        XCTAssertEqual(try recordedWrites().count, 0)

        reveal(nameField)
        focus(nameField)
        nameField.typeText("Test marathon\n")
        tap(AccessibilityID.goalFormSave)
        require(app.buttons[AccessibilityID.goalEdit], "the new goal")
        snap("175-goal-created")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/goals/create"])
        let sent = try body(writes[0])
        XCTAssertEqual(sent["name"] as? String, "Test marathon")
        XCTAssertEqual(sent["goal_type"] as? String, "marathon")
        XCTAssertEqual(sent["priority"] as? String, "secondary")
    }

    func testEditConflict() throws {
        let message =
            "This goal was changed in another tab or device. Reload to see the latest, then make your change again."
        let answer = #"{"error":"conflict","message":"\#(message)"}"#
        try launch(.normal, routes: [UITestRoute("POST /v1/goals/*/update", status: 409, body: answer)])
        openGoal(Self.demoId)
        tap(AccessibilityID.goalEdit)
        require(nameField, "the form")
        focus(nameField)
        nameField.typeText("X\n")
        let typed = try XCTUnwrap(nameField.value as? String)
        XCTAssertNotEqual(typed, "Half Ironman")
        tap(AccessibilityID.goalFormSave)
        let reload = app.buttons[AccessibilityID.goalFormReload]
        require(reload, "the offer to reload")
        require(element(containing: "changed in another tab or device"), "why")
        snap("176-goal-edit-conflict")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/goals/\(Self.demoId)/update"])
        XCTAssertEqual(try body(writes[0])["expected_updated_at"] as? String, "2026-12-23T07:40:01.59944+00:00")
        XCTAssertEqual(nameField.value as? String, typed, "nothing typed is lost")
        reveal(reload)
        reload.tap()
        let discard = app.alerts.buttons["Discard"]
        require(discard, "the question")
        discard.tap()
        require(nameField, "the form again")
        XCTAssertEqual(nameField.value as? String, "Half Ironman")
    }

    func testMilestoneAddAndDelete() throws {
        try launch(.normal)
        openGoal(Self.demoId)
        tap(AccessibilityID.milestoneAdd)
        let field = app.textFields[AccessibilityID.milestoneName]
        require(field, "milestone form")
        focus(field)
        field.typeText("Test swim\n")
        snap("177-milestone-add")
        app.buttons[AccessibilityID.milestoneSave].tap()
        requireGone(field, "the sheet")
        reveal(notice)
        requireNotice("Milestone saved.")

        tap(AccessibilityID.milestoneDelete(Self.firstMilestoneId))
        let confirm = app.alerts.buttons["Delete milestone"]
        require(confirm, "the question")
        confirm.tap()
        requireNotice("Milestone deleted.")
        XCTAssertEqual(
            try recordedWrites().map(\.path),
            [
                "/v1/goals/\(Self.demoId)/milestones/create",
                "/v1/goals/\(Self.demoId)/milestones/\(Self.firstMilestoneId)/delete",
            ])
    }

    func testMakePrimaryAndPause() throws {
        try launch(.normal)
        openGoal(Self.gravelId)
        tap(AccessibilityID.goalMakePrimary)
        let anyway = app.alerts.buttons["Make primary anyway"]
        require(anyway, "the warning")
        require(element(containing: "Its weekly reviews stop"), "what it stops")
        snap("178-goal-make-primary")
        anyway.tap()
        requireNotice("This is now your primary goal.")
        tap(AccessibilityID.goalStatus("paused"))
        requireNotice("Goal is now paused.")
        XCTAssertEqual(
            try recordedWrites().map(\.path),
            ["/v1/goals/\(Self.gravelId)/make-primary", "/v1/goals/\(Self.gravelId)/status"])
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openGoals()
        snap("179-goals-large-text")
        reveal(row(Self.demoId))
        row(Self.demoId).tap()
        require(app.navigationBars["Goal"], "goal page")
        snap("180-goal-large-text")
        tap(AccessibilityID.goalEdit)
        require(nameField, "the form")
        snap("181-goal-edit-large-text")
    }
}
