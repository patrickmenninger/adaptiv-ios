import XCTest

/// One coach proposal: what would change, approving, rejecting and what was decided. The rules are
/// tested in AdaptivKit.
final class ProposalUITests: UITestCase {
    private static let exerciseId = "5eed0000-0000-4000-8000-000000000604"
    private static let removeId = "5eed0000-0000-4000-8000-000000000606"
    private static let editId = "5eed0000-0000-4000-8000-000000000607"
    private static let createId = "5eed0000-0000-4000-8000-000000000608"
    private static let blockedId = "5eed0000-0000-4000-8000-000000000610"
    private static let failedId = "5eed0000-0000-4000-8000-000000000617"

    private var approve: XCUIElement { app.buttons[AccessibilityID.proposalApprove] }
    private var reject: XCUIElement { app.buttons[AccessibilityID.proposalReject] }
    private var done: XCUIElement { app.staticTexts[AccessibilityID.coachDone] }

    private func openCoach(largeText: Bool = false) throws {
        try launch(.normal, largeText: largeText)
        signInToHome()
        openFromMore("coach")
        require(element(containing: "Weekly AI review is off."), "the Coach page")
    }

    private func open(_ id: String, title: String) {
        let link = app.buttons[AccessibilityID.coachProposal(id)]
        reveal(link)
        link.tap()
        require(app.navigationBars[title], title)
    }

    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        require(app.navigationBars["Coach"], "the Coach page")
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

    private func requireDone(_ text: String) {
        require(app.navigationBars["Coach"], "back on the Coach page")
        require(done, "what happened")
        XCTAssertEqual(done.label, text)
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testApprove() throws {
        try openCoach()
        open(Self.exerciseId, title: "Replace an exercise")
        require(element(containing: "Fictional rationale for replace exercise."), "the rationale")
        snap("240-proposal-revise")
        find(approve, "Approve")
        XCTAssertTrue(approve.isEnabled)
        find(reject, "Reject")
        snap("241-proposal-revise-decision")
        // Approve stands above the note.
        reveal(approve)
        approve.tap()
        requireDone("The change was applied to your plan.")
        require(app.buttons[AccessibilityID.coachDoneWorkout], "View the workout")
        snap("242-proposal-applied")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/coach/proposals/\(Self.exerciseId)/approve"])
        XCTAssertTrue(try body(writes[0]).isEmpty)
    }

    func testRejectWithANote() throws {
        try openCoach()
        open(Self.editId, title: "Edit a workout")
        find(element(containing: "Leg Press"), "the new outline")
        snap("243-proposal-edit")
        let field = app.descendants(matching: .any)[AccessibilityID.proposalNote].firstMatch
        find(field, "the note")
        focus(field)
        field.typeText("Not this week")
        app.buttons["Done"].firstMatch.tap()
        find(reject, "Reject")
        reject.tap()
        requireDone("The proposal was rejected.")
        XCTAssertFalse(app.buttons[AccessibilityID.coachDoneWorkout].exists)
        snap("244-proposal-rejected")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/coach/proposals/\(Self.editId)/reject"])
        XCTAssertEqual(try body(writes[0])["note"] as? String, "Not this week")
    }

    func testBlocked() throws {
        try openCoach()
        open(Self.blockedId, title: "Move a workout")
        require(element(containing: "approving is turned off"), "why")
        snap("245-proposal-blocked")
        find(reject, "Reject")
        XCTAssertTrue(reject.isEnabled)
        require(approve, "Approve")
        XCTAssertFalse(approve.isEnabled)
        snap("246-proposal-blocked-decision")
        XCTAssertEqual(try recordedWrites().count, 0)
    }

    func testRemoveCreateAndDecided() throws {
        try openCoach()
        open(Self.removeId, title: "Remove a workout")
        find(element(containing: "Approving marks this workout as skipped"), "what approving does")
        snap("247-proposal-remove")
        goBack()

        open(Self.createId, title: "Extend the plan")
        find(element(containing: "2 new workouts would be added"), "how many")
        find(element(containing: "Parity Extension Run"), "the first workout")
        snap("248-proposal-create")
        goBack()

        open(Self.failedId, title: "Move a workout")
        find(element(containing: "Note: The workout changed."), "the outcome")
        XCTAssertFalse(approve.exists)
        XCTAssertFalse(reject.exists)
        snap("249-proposal-decided")
        XCTAssertEqual(try recordedWrites().count, 0)
    }

    func testLargeText() throws {
        try fullRunOnly()
        try openCoach(largeText: true)
        open(Self.exerciseId, title: "Replace an exercise")
        snap("250-proposal-large-text")
        find(element(containing: "Before: Barbell Row"), "the change")
        snap("251-proposal-changes-large-text")
        find(reject, "Reject")
        snap("252-proposal-decision-large-text")
    }
}
