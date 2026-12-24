import XCTest

/// The one thing that must never break: a workout is logged and finished.
final class LoggingUITests: UITestCase {
    private func finish(session: String) {
        tap(app.buttons[AccessibilityID.loggerFinish], "Finish")
        tap(app.buttons[AccessibilityID.loggerConfirmFinish], "the question before finishing")
        requireWrite("/v1/sessions/\(session)/finish")
    }

    func testStrength() throws {
        let id = try recordedId("session-live-strength", "session")
        try launch("session/\(id)")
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
        let running = try changedAnswer("session-live-cardio") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["status"] = "in_progress"
            view["session"] = session
            view["events"] = [["event": "start", "at": "2026-12-22T18:00:00+00:00"]]
        }
        try launch("session/\(id)", routes: [UITestRoute("GET /v1/views/sessions/*", body: running)])
        tap(app.buttons[AccessibilityID.cardioNext], "Start step")
        snap("101-logging-cardio")
        finish(session: id)
    }
}
