import XCTest

/// Settings' coach switches and tokens, the weight page and the weigh-in reminder. The rules are tested
/// in AdaptivKit.
final class CoachAccessUITests: UITestCase {
    private static let token = "ui-test-coach-token"
    private static let activeTokenId = "5eed0000-0000-4000-8000-000000000096"

    private var nameField: XCUIElement { app.textFields[AccessibilityID.settingsName] }
    private var weekly: XCUIElement { app.switches[AccessibilityID.coachSwitch("weeklyReview")] }
    private var nutrition: XCUIElement { app.switches[AccessibilityID.coachSwitch("nutrition")] }
    private var autoApply: XCUIElement { app.switches[AccessibilityID.coachSwitch("autoApply")] }
    private var confirmButton: XCUIElement { app.buttons[AccessibilityID.coachConfirm] }
    private var tokenValue: XCUIElement { app.staticTexts[AccessibilityID.coachTokenValue] }
    private var reminder: XCUIElement { app.switches[AccessibilityID.weighInToggle] }
    private var reminderDay: XCUIElement { app.buttons[AccessibilityID.weighInDay] }

    private func openSettings() {
        signInToHome()
        openTab("More")
        require(element(containing: "America/New_York"), "the profile card")
        openFromMore("settings")
        require(nameField, "the form")
    }

    private func tap(_ element: XCUIElement) {
        revealFully(element)
        element.tap()
    }

    private func requireValue(
        _ element: XCUIElement, _ value: String, _ what: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: Self.timeout), .completed, what, file: file, line: line)
    }

    /// A menu picker says its choice in its label or its value.
    private func requireText(
        _ element: XCUIElement, _ text: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text), object: element)
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: Self.timeout), .completed, "Missing: \(text)",
            file: file, line: line)
    }

    private func type(_ text: String, into field: XCUIElement) {
        revealFully(field)
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        focus(field)
        field.typeText(text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testSwitches() throws {
        try launch(
            .normal,
            routes: [UITestRoute("POST /v1/settings/coach-nutrition", status: 500, times: 1)])
        openSettings()
        // Typed and not saved: it has to survive the switches.
        type(" B", into: nameField)

        revealFully(weekly)
        requireValue(weekly, "0", "off at first")
        weekly.tap()
        require(element(containing: "Weekly AI review is on."), "the message")
        requireValue(weekly, "1", "on")
        snap("280-coach-switches")

        tap(autoApply)
        require(confirmButton, "the question")
        revealFully(confirmButton)
        snap("281-coach-confirm")
        tap(app.buttons[AccessibilityID.coachCancel])
        requireGone(confirmButton, "the question")
        requireValue(autoApply, "0", "still off")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/settings/coach-weekly-review"])
        tap(autoApply)
        tap(confirmButton)
        require(element(containing: "Automatic changes are on."), "the message")
        requireValue(autoApply, "1", "on")
        // Off is immediate.
        tap(autoApply)
        require(element(containing: "Automatic changes are off."), "the message")
        requireValue(autoApply, "0", "off")

        tap(nutrition)
        require(element(containing: "Could not save the setting. Try again."), "why it stayed off")
        requireValue(nutrition, "0", "the server's value")

        revealFully(nameField)
        XCTAssertEqual(nameField.value as? String, "Alex B")
        tap(app.buttons[AccessibilityID.settingsSave])
        require(element(containing: "Settings saved."), "no conflict after the switches")

        let writes = try recordedWrites()
        XCTAssertEqual(
            writes.map(\.path),
            [
                "/v1/settings/coach-weekly-review", "/v1/settings/coach-auto-apply",
                "/v1/settings/coach-auto-apply", "/v1/settings/coach-nutrition", "/v1/settings/update",
            ])
        XCTAssertEqual(try body(writes[0])["enabled"] as? Bool, true)
        XCTAssertEqual(try body(writes[2])["enabled"] as? Bool, false)
        XCTAssertEqual(
            try body(writes[4])["expected_updated_at"] as? String, "2027-01-01T00:00:00.000002+00:00")
    }

    func testTokens() throws {
        try launch(.normal)
        openSettings()
        let create = app.buttons[AccessibilityID.coachTokenCreate]
        tap(create)
        require(element(containing: "Enter a label"), "the label's error")
        type("Phone routine", into: app.textFields[AccessibilityID.coachTokenLabel])
        tap(app.buttons[AccessibilityID.coachTokenScope("plans:requests")])
        tap(create)
        require(tokenValue, "the new token")
        XCTAssertEqual(tokenValue.label, Self.token)
        tap(app.buttons[AccessibilityID.coachTokenCopy])
        require(element(containing: "The clipboard forgets it"), "copied")
        revealFully(tokenValue)
        snap("282-coach-token-created")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/coach-tokens/create"])
        XCTAssertEqual(try body(writes[0])["label"] as? String, "Phone routine")
        XCTAssertEqual(
            try body(writes[0])["scopes"] as? [String], ["plans:propose", "review:read", "review:propose"])

        // Gone once the page was left.
        app.navigationBars["Settings"].buttons.firstMatch.tap()
        require(app.navigationBars["More"], "left")
        openFromMore("settings")
        require(nameField, "the form again")
        let revoke = app.buttons[AccessibilityID.coachTokenRevoke(Self.activeTokenId)]
        revealFully(revoke)
        XCTAssertFalse(tokenValue.exists)
        require(element(containing: "Phone routine"), "the new token in the list")
        snap("283-coach-token-list")

        revoke.tap()
        let cancel = app.alerts.buttons["Cancel"]
        require(cancel, "the question")
        snap("284-coach-token-revoke")
        cancel.tap()
        XCTAssertEqual(try recordedWrites().count, 1, "cancel sends nothing")
        tap(revoke)
        let confirm = app.alerts.buttons["Revoke"]
        require(confirm, "the question again")
        confirm.tap()
        requireGone(revoke, "the button of a revoked token")
        XCTAssertEqual(
            try recordedWrites().last?.path, "/v1/coach-tokens/\(Self.activeTokenId)/revoke")
    }

    func testWeightPage() throws {
        let empty = try changedAnswer("weight") { view in
            view["entries"] = [Any]()
            view["latest"] = NSNull()
        }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/settings/weight", status: 500, times: 1),
                UITestRoute("GET /v1/views/settings/weight", body: empty, times: 1),
            ])
        openSettings()
        let row = app.buttons[AccessibilityID.settingsWeight]
        revealFully(row)
        XCTAssertTrue(row.label.contains("77.3 kg · 22 Dec 2026"), row.label)
        row.tap()
        require(element(containing: "Could not load weight."), "the error")
        snap("285-weight-error")
        retryButton.tap()
        require(element(containing: "No weight from MyNetDiary yet."), "the empty state")
        snap("286-weight-empty")

        app.navigationBars["Weight"].buttons.firstMatch.tap()
        tap(row)
        require(element(containing: "Wed, 23 Dec 2026"), "the latest weigh-in")
        require(element(containing: "22 of 30 days with data"), "the chart's days")
        snap("287-weight")
        revealFully(app.staticTexts[AccessibilityID.weightUpdated])
        snap("288-weight-bottom")
    }

    func testWeighInReminder() throws {
        try launch(.normal)
        openSettings()
        revealFully(reminder)
        requireValue(reminder, "0", "off until turned on")
        reminder.tap()
        require(reminderDay, "the day")
        requireValue(reminder, "1", "on")
        requireText(reminderDay, "Sunday")
        revealFully(reminderDay)
        snap("289-weigh-in-on")
        reminderDay.tap()
        // Not Monday: the form's week start says that too.
        let wednesday = app.buttons["Wednesday"]
        require(wednesday, "the menu")
        wednesday.tap()
        requireText(reminderDay, "Wednesday")
        tap(reminder)
        requireGone(reminderDay, "the day when off")
        requireValue(reminder, "0", "off")

        // The same app with notifications refused.
        app.terminate()
        app.launchEnvironment["ADAPTIV_UITEST_NOTIFICATIONS"] = "blocked"
        app.launch()
        openSettings()
        revealFully(reminder)
        reminder.tap()
        let blocked = app.staticTexts[AccessibilityID.weighInBlocked]
        require(blocked, "why it cannot be on")
        requireValue(reminder, "0", "it does not claim to work")
        XCTAssertFalse(reminderDay.exists)
        revealFully(app.buttons[AccessibilityID.weighInOpenSettings])
        snap("290-weigh-in-blocked")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openSettings()
        revealFully(weekly)
        snap("291-coach-large-text")
        revealFully(app.buttons[AccessibilityID.coachTokenCreate])
        snap("292-coach-tokens-large-text")
    }
}
