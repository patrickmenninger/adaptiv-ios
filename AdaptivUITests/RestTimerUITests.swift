import XCTest

/// The rest timer on the recorded running session, and the Live Activity's views. Rests are long and
/// labels and ends are compared, so that nothing depends on how long a step takes. The app records the
/// notifications and activities it would make.
final class RestTimerUITests: UITestCase {
    /// The session of "session-live-strength": Back Squat rests 3:00 and has one set logged; Barbell Row and
    /// Bench Press are a superset with a rest of 2:00.
    private static let sessionId = "00000000-0000-4000-8000-000000009001"
    private static let identifier = "rest.00000000-0000-4000-8000-000000009001"

    private var bar: XCUIElement { app.buttons[AccessibilityID.activeWorkoutBar] }
    private var restLabel: XCUIElement { anything(AccessibilityID.restLabel) }
    private var restTime: XCUIElement { anything(AccessibilityID.restTime) }

    private var runningRoute: UITestRoute {
        let body = """
            {"session":{"id":"\(Self.sessionId)","status":"in_progress","kind":"strength",\
            "title":"Full Body Strength","sport":null,\
            "events":[{"event":"start","at":"2026-12-22T17:00:00+00:00"}]}}
            """
        return UITestRoute("GET /v1/views/active-session", body: body)
    }

    private func openLogger(largeText: Bool = false, alertsOff: Bool = false, routes: [UITestRoute] = []) throws {
        try launch(.normal, largeText: largeText, routes: [runningRoute] + routes, alertsOff: alertsOff)
        signInToHome()
        require(bar, "workout bar")
        bar.tap()
        require(loggerMenu, "the logger")
        require(anything(AccessibilityID.loggerSet(1, 1, "weight")), "the first set")
    }

    private func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func check(_ exercise: Int, _ set: Int) -> XCUIElement {
        app.buttons[AccessibilityID.loggerSet(exercise, set, "check")]
    }

    private func tap(_ element: XCUIElement) {
        scrollTo(element)
        element.tap()
    }

    /// A button of the rest bar, which is pinned and so needs no scrolling.
    private func tapOnBar(_ identifier: String) {
        let button = app.buttons[identifier]
        require(button, identifier)
        button.tap()
    }

    private func requireLabel(_ element: XCUIElement, contains text: String) {
        require(element, "element labelled \(text)")
        let labelled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(
            XCTWaiter().wait(for: [labelled], timeout: Self.timeout), .completed,
            "\(element.label) does not contain \(text)")
    }

    /// The app writes what it does a moment after the tap.
    private func requireSignals(
        _ what: String, file: StaticString = #filePath, line: UInt = #line,
        _ isThere: ([UITestSignal]) -> Bool
    ) throws {
        let deadline = Date().addingTimeInterval(Self.timeout)
        var signals = try recordedSignals()
        while !isThere(signals), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.2)
            signals = try recordedSignals()
        }
        XCTAssertTrue(isThere(signals), "\(what): \(signals)", file: file, line: line)
    }

    /// The notification's history alone.
    private static func alerts(_ signals: [UITestSignal]) -> [UITestSignal] {
        signals.filter { $0.id == identifier && ($0.kind == "schedule" || $0.kind == "remove") }
    }

    private func scheduledEnd(after count: Int) throws -> Double {
        try requireSignals("\(count + 1) alerts scheduled") { signals in
            signals.filter { $0.kind == "schedule" }.count > count
        }
        return try XCTUnwrap(try recordedSignals().last { $0.kind == "schedule" }?.endsAt)
    }

    private func requireRemoved() throws {
        try requireSignals("the alert is removed") { Self.alerts($0).last?.kind == "remove" }
    }

    func testTheRestBarMovesAndSkips() throws {
        try openLogger()
        XCTAssertFalse(restLabel.exists, "a rest before a set is ticked")
        tap(check(1, 2))
        requireLabel(restLabel, contains: "Rest · Back Squat")
        let first = try scheduledEnd(after: 0)
        try requireSignals("the alert and the activity") { signals in
            signals.filter { $0.kind == "ask" }.count == 1
                && signals.last { $0.kind == "schedule" }?.body == "Next: Back Squat · Set 3 of 3"
                && signals.contains { $0.kind == "start" && $0.id == Self.sessionId }
        }
        snap("200-rest-bar")

        tapOnBar(AccessibilityID.restAdd)
        XCTAssertEqual(try scheduledEnd(after: 1), first + 15, accuracy: 0.5)
        tapOnBar(AccessibilityID.restSubtract)
        XCTAssertEqual(try scheduledEnd(after: 2), first, accuracy: 0.5)

        tapOnBar(AccessibilityID.restSkip)
        requireGone(restLabel, "the skipped rest")
        try requireRemoved()
        XCTAssertEqual(try recordedWrites().count, 0, "a rest is never sent")
    }

    func testUntickingStopsTheRest() throws {
        try openLogger()
        tap(check(1, 2))
        require(restLabel, "the rest")
        _ = try scheduledEnd(after: 0)
        tap(check(1, 2))
        requireGone(restLabel, "the rest of the unticked set")
        try requireRemoved()
    }

    func testASupersetRestsAfterTheRound() throws {
        try openLogger()
        tap(app.buttons[AccessibilityID.loggerClosed(2)])
        requireLabel(anything(AccessibilityID.loggerRestAfterRound), contains: "Rest after round 02:00")

        tap(check(2, 1))
        requireLabel(check(2, 1), contains: "done, tap to undo")
        XCTAssertFalse(restLabel.waitForExistence(timeout: 3), "a rest in the middle of a round")
        XCTAssertFalse(try recordedSignals().contains { $0.kind == "schedule" })

        tap(check(3, 1))
        requireLabel(restLabel, contains: "Rest · after round 1")
        snap("201-rest-superset")
    }

    func testChangingTheRestOfAnExercise() throws {
        try openLogger()
        let pill = app.buttons[AccessibilityID.loggerRest(1)]
        requireLabel(pill, contains: "Back Squat: Rest: 3:00, change rest")
        tap(pill)
        let short = app.buttons["0:30"]
        require(short, "the presets")
        short.tap()
        snap("202-rest-sheet")
        app.buttons[AccessibilityID.restDone].tap()
        requireLabel(pill, contains: "Rest: 0:30")

        tap(check(1, 2))
        requireLabel(restTime, contains: "00:")

        // Off: the next set starts no rest.
        tap(pill)
        let off = app.buttons["Off"]
        require(off, "Off")
        off.tap()
        app.buttons[AccessibilityID.restDone].tap()
        requireLabel(pill, contains: "Rest: Off")
        tap(check(1, 2))
        requireGone(restLabel, "the rest of the unticked set")
        tap(check(1, 2))
        requireLabel(check(1, 2), contains: "done, tap to undo")
        XCTAssertFalse(restLabel.waitForExistence(timeout: 3), "a rest that is off")
    }

    func testTheRestSurvivesAKill() throws {
        try openLogger()
        tap(check(1, 2))
        require(restLabel, "the rest")
        let end = try scheduledEnd(after: 0)

        try launch(.normal, reset: false, routes: [runningRoute])
        require(bar, "workout bar")
        bar.tap()
        requireLabel(restLabel, contains: "Rest · Back Squat")
        XCTAssertEqual(try scheduledEnd(after: 0), end, accuracy: 0.5)
    }

    func testFinishRemovesTheAlertAndEndsTheActivity() throws {
        let finished = try changedAnswer("session-strength") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["id"] = Self.sessionId
            view["session"] = session
        }
        try openLogger(routes: [
            UITestRoute("GET /v1/views/sessions/*", fixture: "session-live-strength", times: 1),
            UITestRoute("GET /v1/views/sessions/*", body: finished),
        ])
        tap(check(1, 2))
        _ = try scheduledEnd(after: 0)
        tap(app.buttons[AccessibilityID.loggerFinish])
        tap(app.buttons[AccessibilityID.loggerConfirmFinish])
        require(app.buttons[AccessibilityID.finishedTab("workout")], "the finished workout")
        try requireRemoved()
        try requireSignals("the activity ends") { $0.contains { $0.kind == "end" && $0.id == Self.sessionId } }
    }

    func testWithNotificationsOffTheBarSaysSo() throws {
        try openLogger(alertsOff: true)
        tap(check(1, 2))
        requireLabel(anything(AccessibilityID.restNote), contains: "No alert: notifications are off")
        requireLabel(restLabel, contains: "Rest · Back Squat")
        XCTAssertFalse(try recordedSignals().contains { $0.kind == "schedule" || $0.kind == "ask" })
        snap("203-rest-no-alert")
    }

    func testTheViewsOfTheActivity() throws {
        try launch(.normal, gallery: true)
        require(anything(AccessibilityID.gallerySample("resting")), "resting")
        require(element(containing: "Rest · Back Squat"), "the rest's label")
        require(element(containing: "Rest over"), "the stale view")
        require(element(containing: "Next: Barbell Row · Set 1 of 2"), "the next set")
        snap("204-activity-views")
        reveal(anything(AccessibilityID.gallerySample("island")))
        drag(up: true)
        snap("205-activity-island")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try openLogger(largeText: true)
        tap(check(1, 2))
        require(restLabel, "the rest")
        snap("206-rest-large-text")
        reveal(app.buttons[AccessibilityID.loggerRest(1)])
        snap("207-rest-large-text-card")
    }
}
