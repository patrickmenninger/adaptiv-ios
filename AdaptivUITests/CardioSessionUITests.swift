import XCTest

/// The cardio session on the recorded running run. The mock does not change after a write, so routes say
/// what is read next. Nothing here depends on how much time has passed.
final class CardioSessionUITests: UITestCase {
    /// The session of "session-live-cardio".
    private static let sessionId = "00000000-0000-4000-8000-000000009002"
    private static let retryMessage = "Couldn't finish — no connection. Your workout is kept on this phone."

    private var bar: XCUIElement { app.buttons[AccessibilityID.activeWorkoutBar] }
    private var next: XCUIElement { app.buttons[AccessibilityID.cardioNext] }
    private var back: XCUIElement { app.buttons[AccessibilityID.cardioBack] }
    private var finish: XCUIElement { app.buttons[AccessibilityID.loggerFinish] }
    private var confirmFinish: XCUIElement { app.buttons[AccessibilityID.loggerConfirmFinish] }
    private var place: XCUIElement { app.staticTexts[AccessibilityID.cardioNowPlace] }

    private func runningRoute(_ sport: String) -> UITestRoute {
        let body = """
            {"session":{"id":"\(Self.sessionId)","status":"in_progress","kind":"cardio",\
            "title":"Easy Run","sport":"\(sport)",\
            "events":[{"event":"start","at":"2026-12-22T18:00:00+00:00"}]}}
            """
        return UITestRoute("GET /v1/views/active-session", body: body)
    }

    /// The running view: the recorded one, not paused, of the sport and with the steps given.
    private func live(sport: String = "run", steps: [[String: Any]]? = nil) throws -> String {
        try changedAnswer("session-live-cardio") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["status"] = "in_progress"
            view["session"] = session
            view["events"] = [["event": "start", "at": "2026-12-22T18:00:00+00:00"]]
            var plan = view["plan"] as? [String: Any] ?? [:]
            plan["sport"] = sport
            view["plan"] = plan
            if let steps { view["steps"] = steps }
        }
    }

    private func liveRoute(_ body: String, times: Int? = nil) -> UITestRoute {
        UITestRoute("GET /v1/views/sessions/*", body: body, times: times)
    }

    /// The first read is the running session, every later one a finished one that holds no notes, changes
    /// or edited steps.
    private func finishedAfterwards(_ running: String) throws -> [UITestRoute] {
        let finished = try changedAnswer("session-cardio") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["id"] = Self.sessionId
            for field in ["perceived_effort_rpe", "feeling", "fatigue", "pain_level", "notes"] {
                session[field] = NSNull()
            }
            view["session"] = session
        }
        return [liveRoute(running, times: 1), liveRoute(finished)]
    }

    private func open(
        sport: String = "run", largeText: Bool = false, routes: [UITestRoute]
    ) throws {
        try launch(.normal, largeText: largeText, routes: [runningRoute(sport)] + routes)
        signInToHome()
        require(bar, "workout bar")
        bar.tap()
        require(loggerMenu, "the session")
        require(app.buttons[AccessibilityID.cardioElapsed], "the clock")
    }

    private func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Clear of the tab bar and of the pinned buttons, which would get the tap.
    private func tap(_ element: XCUIElement) {
        scrollTo(element)
        for _ in 0..<15 where next.exists && element.frame.maxY > next.frame.minY {
            drag(up: true)
        }
        element.tap()
    }

    private func note(_ text: String, into identifier: String) {
        let field = anything(identifier)
        tap(field)
        focus(field)
        field.typeText(text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func requirePlace(_ text: String) {
        require(place, "the step")
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: place)
        XCTAssertEqual(
            XCTWaiter().wait(for: [shown], timeout: Self.timeout), .completed, "Shows \(place.label), not \(text)")
    }

    func testStepForwardAndBackSurvivesAKill() throws {
        let running = try live()
        try open(routes: [liveRoute(running)])
        requirePlace("Step 1 / 8")
        XCTAssertEqual(next.label, "Start step")
        XCTAssertFalse(back.isEnabled)
        snap("182-cardio-not-started")

        next.tap()
        requirePlace("Step 1 / 8")
        next.tap()
        requirePlace("Step 2 / 8 · round 1/3")
        next.tap()
        requirePlace("Step 3 / 8 · round 1/3")
        back.tap()
        requirePlace("Step 2 / 8 · round 1/3")
        XCTAssertEqual(next.label, "Lap · next step")
        require(anything(AccessibilityID.cardioRep), "the rep")
        snap("183-cardio-repeat")

        try launch(.normal, reset: false, routes: [runningRoute("run"), liveRoute(running)])
        require(bar, "workout bar")
        bar.tap()
        requirePlace("Step 2 / 8 · round 1/3")
        XCTAssertEqual(try recordedWrites().count, 0, "nothing is sent before Finish")
    }

    func testEditStepsAndFinish() throws {
        try open(routes: try finishedAfterwards(try live()))
        next.tap()
        next.tap()
        requirePlace("Step 2 / 8 · round 1/3")

        tap(app.buttons[AccessibilityID.cardioEdit])
        require(anything(AccessibilityID.builderStep("1", "done")), "the done step is read only")
        XCTAssertFalse(app.buttons[AccessibilityID.builderStep("1", "header")].exists, "a done step opens")
        requireGone(next, "the pinned buttons")
        snap("184-cardio-editor")
        tap(app.buttons[AccessibilityID.builderStep("3", "header")])
        tap(app.buttons[AccessibilityID.builderStep("3", "remove")])
        tap(app.buttons[AccessibilityID.cardioEditSave])
        note("Short on time", into: AccessibilityID.cardioEditReason)
        tap(app.buttons[AccessibilityID.cardioEditConfirm])

        requirePlace("Step 2 / 7 · round 1/3")
        let change = anything(AccessibilityID.loggerChange(1))
        scrollTo(change)
        XCTAssertTrue(change.label.contains("Removed Cool-down"), change.label)
        XCTAssertFalse(app.buttons[AccessibilityID.loggerChangeDelete(1)].exists, "a step change can be deleted")
        snap("185-cardio-changes")

        tap(finish)
        tap(confirmFinish)
        // The finished session does not hold the steps, so the log is kept.
        require(anything(AccessibilityID.leftoverNotice), "the log that is only here")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/\(Self.sessionId)/finish"])
        XCTAssertTrue(writes[0].body.contains("\"steps\""), writes[0].body)
        XCTAssertTrue(writes[0].body.contains("Short on time"), writes[0].body)
    }

    func testFinishAsPlanned() throws {
        try open(routes: try finishedAfterwards(try live()))
        next.tap()
        tap(finish)
        require(element(containing: "Finish this workout?"), "the question")
        tap(confirmFinish)
        require(app.buttons[AccessibilityID.finishedTab("workout")], "the finished workout")
        XCTAssertFalse(anything(AccessibilityID.leftoverNotice).waitForExistence(timeout: 5), "A log is left")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/\(Self.sessionId)/finish"])
        XCTAssertFalse(writes[0].body.contains("\"steps\""), writes[0].body)
    }

    func testAFailedFinishKeepsTheLog() throws {
        try open(routes: [
            liveRoute(try live()),
            UITestRoute("POST /v1/sessions/*/finish", status: 500, body: "{}", times: 1),
        ])
        next.tap()
        next.tap()
        tap(finish)
        tap(confirmFinish)
        let failure = element(containing: Self.retryMessage)
        require(failure, "why it failed")
        scrollTo(failure)
        snap("186-cardio-finish-failed")
        requirePlace("Step 2 / 8 · round 1/3")

        // The same log again.
        tap(confirmFinish)
        requireGone(failure, "the failure")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.count, 2)
        XCTAssertEqual(writes.first?.body.count, writes.last?.body.count)
    }

    func testSwimCounterAndResult() throws {
        let running = try live(sport: "swim")
        try open(sport: "swim", routes: [liveRoute(running)])
        let add = app.buttons[AccessibilityID.cardioAddLength]
        tap(add)
        tap(add)
        tap(add)
        tap(app.buttons[AccessibilityID.cardioRemoveLength])
        tap(add)
        require(element(containing: "Distance: 75 m"), "the distance")
        XCTAssertFalse(next.exists, "a swim has no step buttons")
        snap("187-cardio-swim")

        try launch(.normal, reset: false, routes: [runningRoute("swim"), liveRoute(running)])
        require(bar, "workout bar")
        bar.tap()
        require(element(containing: "Distance: 75 m"), "the count after a kill")
        XCTAssertEqual(try recordedWrites().count, 0, "the count is not sent")

        tap(app.buttons[AccessibilityID.cardioUseDistance])
        let distance = app.textFields[AccessibilityID.cardioResult("distance")]
        require(distance, "the result fields")
        XCTAssertEqual(distance.value as? String, "75")
        tap(app.buttons[AccessibilityID.cardioSaveResults])
        require(element(containing: "Results saved."), "saved")
        snap("188-cardio-results")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/\(Self.sessionId)/cardio-results"])
        XCTAssertTrue(writes[0].body.contains("\"distance_m\":75"), writes[0].body)
    }

    func testBikeTargets() throws {
        let step: [String: Any] = [
            "id": "00000000-0000-4000-8000-000000000601", "parent_step_id": NSNull(), "position": 0,
            "step_type": "active", "repeat_count": NSNull(), "duration_s": 1200, "distance_m": NSNull(),
            "targets": [
                ["metric": "hr_zone", "low": 3, "high": 3], ["metric": "power_w", "low": 200, "high": 220],
                ["metric": "cadence_rpm", "low": 85, "high": 95],
            ],
            "notes": "Seated", "exercise_id": NSNull(),
        ]
        try open(sport: "bike", routes: [liveRoute(try live(sport: "bike", steps: [step]))])
        requirePlace("Step 1 / 1")
        let zones = anything(AccessibilityID.cardioZones)
        require(zones, "the zones")
        XCTAssertEqual(zones.label, "Target zone 3")
        require(element(containing: "Power: 200–220 W"), "the power target")
        require(element(containing: "Cadence: 85–95 rpm"), "the cadence target")
        next.tap()
        XCTAssertEqual(next.label, "Next step")
        XCTAssertFalse(next.isEnabled, "there is no step after the last")
        snap("189-cardio-bike")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try open(largeText: true, routes: [liveRoute(try live())])
        next.tap()
        snap("190-cardio-large-text")
        scrollTo(app.buttons[AccessibilityID.cardioEdit])
        snap("191-cardio-large-text-steps")
        scrollTo(finish)
        snap("192-cardio-large-text-end")
    }
}
