import XCTest

/// The Live Activity's "Log set", pressed on a stand-in above the app that draws the real Lock Screen view
/// with what the app gave the activity (a UI test cannot reach a real one). On the recorded running
/// session; nothing depends on how long a step takes.
final class WorkoutActivityUITests: UITestCase {
    /// The session of "session-live-strength": Back Squat has set 1 of 3 logged; Barbell Row ("BW × 10",
    /// then a set without reps) and Bench Press are a superset.
    private static let sessionId = "00000000-0000-4000-8000-000000009001"

    private var bar: XCUIElement { app.buttons[AccessibilityID.activeWorkoutBar] }
    private var restLabel: XCUIElement { anything(AccessibilityID.restLabel) }
    private var logSet: XCUIElement { app.buttons["activity.logSet"] }

    private func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func check(_ exercise: Int, _ set: Int) -> XCUIElement {
        app.buttons[AccessibilityID.loggerSet(exercise, set, "check")]
    }

    private func openLogger() throws {
        let body = """
            {"session":{"id":"\(Self.sessionId)","status":"in_progress","kind":"strength",\
            "title":"Full Body Strength","sport":null,\
            "events":[{"event":"start","at":"2026-12-22T17:00:00+00:00"}]}}
            """
        try launch(.normal, routes: [UITestRoute("GET /v1/views/active-session", body: body)], activity: true)
        signInToHome()
        require(bar, "workout bar")
        bar.tap()
        require(loggerMenu, "the logger")
        require(anything(AccessibilityID.loggerSet(1, 1, "weight")), "the first set")
        // The stand-in appears with the activity and moves the screen down.
        require(logSet, "Log set on the activity")
    }

    private func requireLabel(_ element: XCUIElement, contains text: String) {
        require(element, "element labelled \(text)")
        let labelled = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(
            XCTWaiter().wait(for: [labelled], timeout: Self.timeout), .completed,
            "\(element.label) does not contain \(text)")
    }

    /// A button of the rest bar, which is pinned and so needs no scrolling.
    private func skipOnBar() {
        let skip = app.buttons[AccessibilityID.restSkip]
        require(skip, "Skip on the rest bar")
        skip.tap()
        requireGone(restLabel, "the skipped rest")
    }

    /// Longer than "Log set" is ignored after a press of the activity.
    private func waitOutTheGuard() {
        Thread.sleep(forTimeInterval: 2)
    }

    func testLogSetTicksTheShownSetAndStartsTheRest() throws {
        try openLogger()
        requireLabel(logSet, contains: "Log set: Back Squat, set 2 of 3, 100 kg × 5 · RPE 8")
        XCTAssertFalse(restLabel.exists, "a rest before a set is logged")
        snap("208-activity-log-set")

        logSet.tap()
        requireLabel(restLabel, contains: "Rest · Back Squat")
        requireLabel(check(1, 2), contains: "done, tap to undo")
        requireGone(logSet, "Log set while resting")
        snap("209-activity-logged")
        XCTAssertEqual(try recordedWrites().count, 0, "a logged set is not sent before Finish")
    }

    func testADoubleTapLogsOneSetAndAnInvalidSetOpensTheApp() throws {
        try openLogger()
        // Ticked in the app, so that the superset is next and no press of the activity holds it back.
        scrollTo(check(1, 2))
        check(1, 2).tap()
        skipOnBar()
        scrollTo(check(1, 3))
        check(1, 3).tap()
        skipOnBar()

        // Mid-round no rest starts, so the next set's button is under the finger at once.
        requireLabel(logSet, contains: "Barbell Row, set 1 of 2, BW × 10")
        logSet.doubleTap()
        requireLabel(logSet, contains: "Bench Press, set 1 of 2, 70 kg × 8 · RPE 7.5")
        // Time for a second press, had it counted, to show.
        waitOutTheGuard()
        requireLabel(check(2, 1), contains: "done, tap to undo")
        requireLabel(check(3, 1), contains: "Mark Bench Press set 1 done")
        XCTAssertFalse(restLabel.exists, "a rest in the middle of a round")

        logSet.tap()
        requireLabel(restLabel, contains: "Rest · after round 1")
        skipOnBar()

        // The second set of Barbell Row has no reps in the plan.
        let open = anything("activity.openToLog")
        requireLabel(open, contains: "Open to log: Barbell Row, set 2 of 2")
        XCTAssertFalse(logSet.exists, "Log set for a set without reps")
        snap("210-activity-open-to-log")
        XCTAssertEqual(try recordedWrites().count, 0, "a logged set is not sent before Finish")
    }

    func testTheViewsOfTheSet() throws {
        try launch(.normal, gallery: true)
        require(anything(AccessibilityID.gallerySample("resting")), "resting")
        require(element(containing: "Open to log: Barbell Row, set 2 of 2"), "the set that cannot be logged")
        reveal(anything(AccessibilityID.gallerySample("islandWorking")))
        drag(up: true)
        snap("211-activity-island-set")
        reveal(anything(AccessibilityID.gallerySample("compact")))
        drag(up: true)
        require(element(containing: "1:02:41"), "a workout over an hour")
        snap("212-activity-compact")
    }
}
