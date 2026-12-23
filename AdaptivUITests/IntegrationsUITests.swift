import XCTest

/// The Integrations and Export pages. The rules and words are tested in AdaptivKit.
final class IntegrationsUITests: UITestCase {
    private var sync: XCUIElement { app.buttons[AccessibilityID.integrationsSync] }

    private func openPage(_ name: String) {
        signInToHome()
        openFromMore(name)
    }

    /// The recorded page with the Garmin part changed.
    private func garmin(_ change: @escaping (inout [String: Any]) -> Void) throws -> String {
        try changedAnswer("integrations") { view in
            var garmin = view["garmin"] as? [String: Any] ?? [:]
            change(&garmin)
            view["garmin"] = garmin
        }
    }

    /// An answer after a failed run: the button says "Retry".
    private func failedRun() throws -> String {
        try garmin { garmin in
            garmin["status"] = "error"
            garmin["action"] = "Garmin did not answer."
            garmin["last_error"] = "Garmin did not answer."
            garmin["sync"] = ["allowed": true, "reason": NSNull(), "retry": true] as [String: Any]
        }
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testPageSyncAndKeyDate() throws {
        try launch(
            .normal,
            routes: [UITestRoute("GET /v1/views/integrations", body: try failedRun(), times: 1)])
        openPage("integrations")
        require(element(containing: "Status: Error"), "the status")
        require(element(containing: "Garmin did not answer."), "what to do")
        snap("300-integrations-error")

        scrollTo(sync)
        XCTAssertEqual(sync.label, "Retry")
        sync.tap()
        require(element(containing: "Sync finished."), "the summary")
        // Read again: the recorded page follows. (MyNetDiary says "Status: OK" all along.)
        requireGone(element(containing: "Status: Error"), "the old status")
        XCTAssertEqual(sync.label, "Sync now")
        snap("301-integrations-synced")
        var writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/integrations/garmin/sync"])
        XCTAssertEqual(try body(writes[0])["trigger"] as? String, "manual_retry")

        let set = app.buttons[AccessibilityID.integrationsKeySet]
        scrollTo(set)
        set.tap()
        let save = app.buttons[AccessibilityID.integrationsKeySave]
        scrollTo(save)
        save.tap()
        require(element(containing: "Saved."), "saved")
        snap("302-integrations-key-saved")
        writes = try recordedWrites()
        XCTAssertEqual(writes.last?.path, "/v1/integrations/garmin/key-expiry")
        XCTAssertEqual(try body(try XCTUnwrap(writes.last))["key_expires_on"] as? String, "2026-12-23")

        scrollTo(element(containing: "Unavailable metrics"))
        snap("303-integrations-bottom")
    }

    func testLostSyncAnswer() throws {
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/integrations", body: try failedRun(), times: 1),
                UITestRoute("POST /v1/integrations/garmin/sync", status: 500),
            ])
        openPage("integrations")
        scrollTo(sync)
        sync.tap()
        require(element(containing: "The server's answer was lost."), "what happened")
        requireGone(element(containing: "Status: Error"), "the old status, read again")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/integrations/garmin/sync"], "sent once")
        scrollTo(element(containing: "The server's answer was lost."))
        snap("304-integrations-sync-lost")
    }

    func testLoadErrorAndKeyProblem() throws {
        let refused = try garmin { garmin in
            garmin["status"] = "auth_error"
            garmin["action"] = "Garmin rejected the API key."
            garmin["last_error"] = "Unauthorized"
            garmin["backoff_until"] = "2099-01-01T12:00:00+00:00"
            garmin["sync"] = ["allowed": false, "reason": "not_owner", "retry": false] as [String: Any]
        }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/integrations", status: 500, times: 1),
                UITestRoute("GET /v1/views/integrations", body: refused),
            ])
        openPage("integrations")
        require(element(containing: "Could not load integration status."), "the error")
        snap("305-integrations-load-error")
        retryButton.tap()
        require(element(containing: "Status: Key problem"), "the status")
        require(element(containing: "Backing off until"), "the schedule")
        snap("306-integrations-key-problem")
        scrollTo(element(containing: "Only the account that owns"))
        XCTAssertFalse(sync.exists)
    }

    func testExport() throws {
        try launch(.normal, routes: [UITestRoute("GET /v1/export/goals", status: 500, times: 1)])
        openPage("export")
        let goals = app.buttons[AccessibilityID.exportRow("goals")]
        require(goals, "the list")
        snap("307-export-list")

        scrollTo(goals)
        goals.tap()
        let retry = app.buttons[AccessibilityID.exportRetry("goals")]
        require(retry, "why it failed")
        scrollTo(retry)
        snap("308-export-failed")
        retry.tap()
        // The share sheet is the system's: only the file's name is looked for.
        let file = element(containing: "adaptiv-goals-2026-12-23")
        require(file, "the file in the share sheet")
        snap("309-export-share")
        let close = app.buttons["Close"].firstMatch
        if close.waitForExistence(timeout: 5) {
            close.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
                .press(
                    forDuration: 0.05,
                    thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        }
        requireGone(file, "the share sheet")
        requireGone(retry, "the error of the first try")
        XCTAssertTrue(try recordedWrites().isEmpty)
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openPage("integrations")
        require(element(containing: "Status: OK"), "the status")
        snap("310-integrations-large-text")
        scrollTo(sync)
        snap("311-integrations-sync-large-text")
        app.navigationBars["Integrations"].buttons.firstMatch.tap()
        require(app.navigationBars["More"], "left")
        openFromMore("export")
        require(app.buttons[AccessibilityID.exportRow("goals")], "the list")
        snap("312-export-large-text")
    }
}
