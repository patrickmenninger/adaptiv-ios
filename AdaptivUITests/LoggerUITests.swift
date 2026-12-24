import XCTest

/// The strength logger on the recorded running session. The mock does not change after a write, so
/// routes say what is read next.
final class LoggerUITests: UITestCase {
    /// The session of "session-live-strength".
    private static let sessionId = "00000000-0000-4000-8000-000000009001"
    private static let retryMessage = "Couldn't finish — no connection. Your workout is kept on this phone."

    private var bar: XCUIElement { app.buttons[AccessibilityID.activeWorkoutBar] }
    private var finish: XCUIElement { app.buttons[AccessibilityID.loggerFinish] }
    private var confirmFinish: XCUIElement { app.buttons[AccessibilityID.loggerConfirmFinish] }

    private var runningRoute: UITestRoute {
        let body = """
            {"session":{"id":"\(Self.sessionId)","status":"in_progress","kind":"strength",\
            "title":"Full Body Strength","sport":null,\
            "events":[{"event":"start","at":"2026-12-22T17:00:00+00:00"}]}}
            """
        return UITestRoute("GET /v1/views/active-session", body: body)
    }

    /// The first read is the running session, every later one the finished one.
    /// - Parameter storesLog: Whether it holds what the logger sends, or was finished elsewhere with other sets.
    private func finishedAfterwards(storesLog: Bool = true) throws -> [UITestRoute] {
        var live: [String: Any] = [:]
        _ = try changedAnswer("session-live-strength") { live = $0 }
        let finished = try changedAnswer("session-strength") { view in
            var session = view["session"] as? [String: Any] ?? [:]
            session["id"] = Self.sessionId
            if storesLog {
                for field in ["perceived_effort_rpe", "feeling", "fatigue", "pain_level", "notes"] {
                    session[field] = NSNull()
                }
                // The logger fills in the last note of an exercise that has none, and sends it.
                let earlier = live["exerciseNotes"] as? [String: String] ?? [:]
                view["blocks"] = (live["blocks"] as? [[String: Any]] ?? []).map { block in
                    var block = block
                    if block["notes"] is NSNull, let id = block["exercise_id"] as? String, let note = earlier[id] {
                        block["notes"] = note
                    }
                    return block
                }
                view["sets"] = live["sets"]
                view["deviations"] = live["deviations"]
            }
            view["session"] = session
        }
        return [
            UITestRoute("GET /v1/views/sessions/*", fixture: "session-live-strength", times: 1),
            UITestRoute("GET /v1/views/sessions/*", body: finished),
        ]
    }

    private func openLogger(largeText: Bool = false, routes: [UITestRoute] = []) throws {
        try launch(.normal, largeText: largeText, routes: [runningRoute] + routes)
        signInToHome()
        require(bar, "workout bar")
        bar.tap()
        require(loggerMenu, "the logger")
        require(value(1, 1, "weight"), "the first set")
    }

    private func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// A value of a set: text once logged, a field while open.
    private func value(_ exercise: Int, _ set: Int, _ field: String) -> XCUIElement {
        anything(AccessibilityID.loggerSet(exercise, set, field))
    }

    private func check(_ exercise: Int, _ set: Int) -> XCUIElement {
        app.buttons[AccessibilityID.loggerSet(exercise, set, "check")]
    }

    /// Not `reveal`: a button half behind the tab bar counts as hittable, and the tab bar gets the tap.
    private func tap(_ element: XCUIElement) {
        scrollTo(element)
        element.tap()
    }

    /// A tap selects what a field holds; the deletes empty it even where it did not.
    private func enter(_ text: String, into element: XCUIElement) {
        scrollTo(element)
        focus(element)
        let delete = String(repeating: XCUIKeyboardKey.delete.rawValue, count: 8)
        element.typeText(delete + text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func note(_ text: String, into identifier: String) {
        let field = anything(identifier)
        scrollTo(field)
        focus(field)
        field.typeText(text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func requireLogged(_ exercise: Int, _ set: Int) {
        let button = check(exercise, set)
        require(button, "set \(set)")
        let logged = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "done, tap to undo"), object: button)
        XCTAssertEqual(XCTWaiter().wait(for: [logged], timeout: Self.timeout), .completed, "Set \(set) is not logged")
    }

    func testLogASet() throws {
        try openLogger()
        require(element(containing: "Exercises: 0 / 3"), "progress")
        require(anything(AccessibilityID.loggerElsewhere), "warning that the workout was started elsewhere")
        requireLogged(1, 1)
        snap("160-logger")

        enter("102.5", into: value(1, 2, "weight"))
        enter("4", into: value(1, 2, "reps"))
        tap(check(1, 2))
        requireLogged(1, 2)
        require(element(containing: "102.5 kg"), "the logged weight")
        snap("161-logger-set-logged")

        // An extra set comes and goes.
        tap(app.buttons[AccessibilityID.loggerAddSet(1)])
        let remove = app.buttons[AccessibilityID.loggerSet(1, 4, "remove")]
        tap(remove)
        requireGone(remove, "the extra set")

        // Another exercise opens with a tap.
        tap(app.buttons[AccessibilityID.loggerClosed(2)])
        require(value(2, 1, "reps"), "the superset")
        require(value(3, 1, "reps"), "its other exercise")
        snap("162-logger-superset")
        XCTAssertEqual(try recordedWrites().count, 0, "nothing is sent before Finish")
    }

    func testARefusedSetIsNamed() throws {
        try openLogger()
        enter("1001", into: value(1, 2, "reps"))
        tap(check(1, 2))
        let error = anything(AccessibilityID.loggerSet(1, 2, "error"))
        require(error, "why the set is refused")
        XCTAssertTrue(error.label.contains("Reps must be a whole number"), error.label)
        XCTAssertTrue(check(1, 2).label.hasPrefix("Mark "), check(1, 2).label)
        snap("163-logger-set-refused")
    }

    func testALogTheServerWouldRefuseIsNotSent() throws {
        let tooHeavy = try changedAnswer("session-live-strength") { view in
            var sets = view["sets"] as? [[String: Any]] ?? []
            sets[0]["weight_kg"] = 1200
            view["sets"] = sets
        }
        try openLogger(routes: [UITestRoute("GET /v1/views/sessions/*", body: tooHeavy)])
        tap(finish)
        tap(confirmFinish)
        require(element(containing: "Back Squat, set 1: weight must be 0 to 1,000 kg"), "the refused set")
        XCTAssertEqual(try recordedWrites().count, 0)
    }

    func testTheLogSurvivesAKill() throws {
        try openLogger()
        enter("4", into: value(1, 2, "reps"))
        tap(check(1, 2))
        requireLogged(1, 2)
        note("Low bar", into: AccessibilityID.loggerNotes(1))
        tap(app.buttons[AccessibilityID.loggerRating("feeling", 4)])
        note("Slept badly", into: AccessibilityID.loggerSessionNotes)

        try launch(.normal, reset: false, routes: [runningRoute])
        require(bar, "workout bar")
        bar.tap()
        requireLogged(1, 1)
        requireLogged(1, 2)
        let exerciseNote = anything(AccessibilityID.loggerNotes(1))
        require(exerciseNote, "exercise note")
        XCTAssertTrue((exerciseNote.value as? String)?.contains("Low bar") == true, "\(exerciseNote.debugDescription)")
        let workoutNote = anything(AccessibilityID.loggerSessionNotes)
        reveal(workoutNote)
        XCTAssertTrue((workoutNote.value as? String)?.contains("Slept badly") == true, "\(workoutNote.debugDescription)")
        XCTAssertTrue(app.buttons[AccessibilityID.loggerRating("feeling", 4)].isSelected)
        snap("164-logger-notes-after-relaunch")
    }

    func testFinish() throws {
        try openLogger(routes: try finishedAfterwards())
        tap(finish)
        require(element(containing: "You will not be able to log more sets."), "the question")
        reveal(app.buttons[AccessibilityID.sessionDiscard])
        snap("165-logger-finish-confirm")
        tap(confirmFinish)
        require(app.buttons[AccessibilityID.finishedTab("workout")], "the finished workout")
        // It would come a moment after the page.
        XCTAssertFalse(anything(AccessibilityID.leftoverNotice).waitForExistence(timeout: 5), "A log is left")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/\(Self.sessionId)/finish"])
        XCTAssertTrue(writes[0].body.contains("\"completed\""), writes[0].body)
    }

    /// The server answers a finish of an already finished session as if it had worked, and stores nothing.
    func testSetsTheServerDoesNotHoldAreKept() throws {
        try openLogger(routes: try finishedAfterwards(storesLog: false))
        tap(finish)
        tap(confirmFinish)
        let notice = anything(AccessibilityID.leftoverNotice)
        require(notice, "the log that is only here")
        snap("171-logger-leftover-log")
        app.buttons[AccessibilityID.leftoverRemove].tap()
        app.alerts.buttons["Delete"].tap()
        requireGone(notice, "the deleted log")
    }

    func testAFailedFinishKeepsTheLog() throws {
        try openLogger(routes: [UITestRoute("POST /v1/sessions/*/finish", status: 500, body: "{}", times: 1)])
        enter("4", into: value(1, 2, "reps"))
        tap(check(1, 2))
        tap(finish)
        tap(confirmFinish)
        let failure = element(containing: Self.retryMessage)
        require(failure, "why it failed")
        reveal(failure)
        snap("166-logger-finish-failed")
        requireLogged(1, 2)

        // The same log again.
        tap(confirmFinish)
        requireGone(failure, "the failure")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.count, 2)
        XCTAssertEqual(writes.first?.body.count, writes.last?.body.count)
    }

    func testEndEarly() throws {
        try openLogger(routes: try finishedAfterwards())
        loggerMenu.tap()
        app.buttons["End early (incomplete)"].firstMatch.tap()
        let end = app.buttons[AccessibilityID.loggerEndConfirm]
        tap(end)
        require(element(containing: "Enter a reason."), "a reason is needed")
        note("Knee", into: AccessibilityID.loggerReason)
        reveal(end)
        snap("167-logger-end-early")
        end.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "the finished workout")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/\(Self.sessionId)/finish"])
        XCTAssertTrue(writes[0].body.contains("\"incomplete\""), writes[0].body)
        XCTAssertTrue(writes[0].body.contains("Knee"), writes[0].body)
    }

    func testLargeText() throws {
        try fullRunOnly()
        try openLogger(largeText: true)
        snap("168-logger-large-text")
        reveal(check(1, 2))
        snap("169-logger-large-text-set")
        reveal(finish)
        snap("170-logger-large-text-end")
    }
}
