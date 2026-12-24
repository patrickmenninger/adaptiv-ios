import XCTest

/// The one thing that must never break: a workout is logged and finished.
final class LoggingUITests: UITestCase {
    private func finish(session: String) {
        tap(app.buttons[AccessibilityID.loggerFinish], "Finish")
        require(app.buttons[AccessibilityID.loggerConfirmFinish], "the question before finishing")
        snap("102-finish")
        tap(app.buttons[AccessibilityID.loggerConfirmFinish], "the question before finishing")
        requireWrite("/v1/sessions/\(session)/finish")
    }

    /// The server says that this workout is running.
    private func running(_ id: String, kind: String) -> UITestRoute {
        UITestRoute(
            "GET /v1/views/active-session",
            body: """
                {"session":{"id":"\(id)","status":"in_progress","kind":"\(kind)","title":"Test workout",\
                "sport":\(kind == "cardio" ? "\"run\"" : "null"),\
                "events":[{"event":"start","at":"2026-12-22T17:00:00+00:00"}]}}
                """)
    }

    func testStrength() throws {
        let id = try recordedId("session-live-strength", "session")
        try launch("session/\(id)", routes: [running(id, kind: "strength")])
        let check = app.buttons[AccessibilityID.loggerSet(1, 1, "check")]
        tap(check, "the first set")
        let logged = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "done"), object: check)
        XCTAssertEqual(XCTWaiter().wait(for: [logged], timeout: Self.timeout), .completed, "The set is not logged")
        snap("100-logging-strength")
        finish(session: id)
    }

    func testCardio() throws {
        let id = try recordedId("session-live-cardio", "session")
        // Recorded while paused.
        let live = try changedAnswer("session-live-cardio") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["status"] = "in_progress"
            view["session"] = session
            view["events"] = [["event": "start", "at": "2026-12-22T18:00:00+00:00"]]
        }
        try launch("session/\(id)", routes: [
                running(id, kind: "cardio"), UITestRoute("GET /v1/views/sessions/*", body: live),
            ])
        tap(app.buttons[AccessibilityID.cardioNext], "Start")
        snap("101-logging-cardio")
        // Small, and big again.
        tap(app.buttons["live.minimise"], "the arrow down")
        let bar = app.buttons[AccessibilityID.activeWorkoutBar]
        require(bar, "the small workout")
        snap("103-minimised")
        tap(bar, "the small workout")
        finish(session: id)
    }
}
