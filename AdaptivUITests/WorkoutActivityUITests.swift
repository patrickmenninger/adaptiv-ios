import XCTest

/// The Live Activity's "Log set" and "Next", pressed on a stand-in above the app that draws the real Lock Screen view
/// with what the app gave the activity (a UI test cannot reach a real one). On the recorded running
/// sessions; nothing depends on how long a step takes.
final class WorkoutActivityUITests: UITestCase {
    /// The session of "session-live-strength": Back Squat has set 1 of 3 logged; Barbell Row ("BW × 10",
    /// then a set without reps) and Bench Press are a superset.
    private static let sessionId = "00000000-0000-4000-8000-000000009001"

    /// The session of "session-live-cardio": a warm-up of 10:00, three rounds of 800 m and 2:00 of recovery,
    /// and a cool-down without a duration.
    private static let cardioId = "00000000-0000-4000-8000-000000009002"

    private var nextStep: XCUIElement { app.buttons["activity.nextStep"] }
    private var place: XCUIElement { app.staticTexts[AccessibilityID.cardioNowPlace] }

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

    private func openCardio() throws {
        let active = """
            {"session":{"id":"\(Self.cardioId)","status":"in_progress","kind":"cardio",\
            "title":"Easy Run","sport":"run",\
            "events":[{"event":"start","at":"2026-12-22T18:00:00+00:00"}]}}
            """
        let running = try changedAnswer("session-live-cardio") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["status"] = "in_progress"
            view["session"] = session
            view["events"] = [["event": "start", "at": "2026-12-22T18:00:00+00:00"]]
        }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/active-session", body: active),
                UITestRoute("GET /v1/views/sessions/*", body: running),
            ], activity: true)
        signInToHome()
        require(bar, "workout bar")
        bar.tap()
        require(loggerMenu, "the session")
        require(nextStep, "the step's button on the activity")
    }

    private func requirePlace(_ text: String) {
        require(place, "the step")
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", text), object: place)
        XCTAssertEqual(
            XCTWaiter().wait(for: [shown], timeout: Self.timeout), .completed, "Shows \(place.label), not \(text)")
    }

    /// The step's notification: what was scheduled and removed, once it is as expected.
    private func requireAlerts(
        _ what: String, file: StaticString = #filePath, line: UInt = #line, _ isThere: ([UITestSignal]) -> Bool
    ) throws {
        func alerts() throws -> [UITestSignal] {
            try recordedSignals().filter {
                $0.id == "rest.\(Self.cardioId)" && ($0.kind == "schedule" || $0.kind == "remove")
            }
        }
        let deadline = Date().addingTimeInterval(Self.timeout)
        var found = try alerts()
        while !isThere(found), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.2)
            found = try alerts()
        }
        XCTAssertTrue(isThere(found), "\(what): \(found)", file: file, line: line)
    }

    func testNextOnTheActivityMovesTheStepAndItsAlarm() throws {
        try openCardio()
        requirePlace("Step 1 / 8")
        requireLabel(nextStep, contains: "Start step: Warm-up")

        nextStep.tap()
        requireLabel(nextStep, contains: "Next step: Active · 800 m")
        // The screen followed: its own button goes on now.
        requireLabel(app.buttons[AccessibilityID.cardioNext], contains: "Lap · next step")
        try requireAlerts("the alarm of the warm-up") {
            $0.last?.kind == "schedule" && $0.last?.body == "Next: Active · 800 m"
        }
        XCTAssertTrue(try recordedSignals().contains { $0.kind == "ask" }, "permission was not asked")
        requirePlace("Step 1 / 8")
        snap("213-activity-step-timed")

        waitOutTheGuard()
        nextStep.tap()
        requirePlace("Step 2 / 8 · round 1/3")
        try requireAlerts("no alarm for a step without a duration") { $0.last?.kind == "remove" }
        snap("214-activity-step-untimed")

        waitOutTheGuard()
        nextStep.doubleTap()
        requirePlace("Step 3 / 8 · round 1/3")
        // Time for a second press, had it counted, to show.
        waitOutTheGuard()
        requirePlace("Step 3 / 8 · round 1/3")
        try requireAlerts("the alarm of the recovery") {
            $0.last?.kind == "schedule" && $0.filter { $0.kind == "schedule" }.count == 2
        }
        XCTAssertEqual(try recordedWrites().count, 0, "nothing is sent before Finish")
    }

    /// Up until the element ends on the screen: the gallery has no bars to scroll clear of.
    private func bringUp(_ element: XCUIElement) {
        require(element, "element to show")
        for _ in 0..<30 where element.frame.maxY > app.windows.firstMatch.frame.maxY - 40 {
            drag(up: true)
        }
    }

    func testTheViewsOfTheStep() throws {
        try launch(.normal, gallery: true)
        require(anything(AccessibilityID.gallerySample("stepTimed")), "a timed step")
        require(element(containing: "Last step — finish when ready"), "the last step")
        require(anything("activity.stepDone"), "a step whose time is up")
        bringUp(anything(AccessibilityID.gallerySample("stepDone")))
        snap("215-activity-step-views")
        bringUp(anything(AccessibilityID.gallerySample("islandStep")))
        snap("216-activity-step-island")
        bringUp(anything(AccessibilityID.gallerySample("compactStep")))
        snap("217-activity-step-compact")
    }

    func testTheViewsOfTheSet() throws {
        try launch(.normal, gallery: true)
        require(anything(AccessibilityID.gallerySample("resting")), "resting")
        require(element(containing: "Open to log: Barbell Row, set 2 of 2"), "the set that cannot be logged")
        // The cardio samples follow, so these stop where the sample ends and not at the end of the page.
        bringUp(anything(AccessibilityID.gallerySample("islandWorking")))
        snap("211-activity-island-set")
        bringUp(anything(AccessibilityID.gallerySample("compact")))
        require(element(containing: "1:02:41"), "a workout over an hour")
        snap("212-activity-compact")
    }
}
