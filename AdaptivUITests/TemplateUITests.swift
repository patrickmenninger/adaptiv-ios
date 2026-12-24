import XCTest

/// General workouts and the "Start workout" sheet: list to start, assigning onto a day that has a
/// workout, an ad-hoc start, and nothing starting while a workout runs. The rules are tested in
/// AdaptivKit.
final class TemplateUITests: UITestCase {
    private static let pushDayId = "5eed0000-0000-4000-8000-000000000020"
    private static let plannedLiftId = "9af27f8b-cae7-4b4c-8b54-7f80e38b4130"
    private static let todaysRunId = "d13bf6b7-52dc-44da-90cb-dd8c20cad474"
    /// The session of "session-live-strength".
    private static let runningId = "00000000-0000-4000-8000-000000009001"
    /// The started session's page; the mock's active session stays empty, so it is shown as finished.
    private static let sessionPage = UITestRoute("GET /v1/views/sessions/*", fixture: "session-cardio")

    private var startButton: XCUIElement { app.buttons[AccessibilityID.startWorkout] }
    private var templateStart: XCUIElement { app.buttons[AccessibilityID.templateStart] }
    private var pushDay: XCUIElement { app.buttons[AccessibilityID.templateRow(Self.pushDayId)] }

    private func tap(_ element: XCUIElement) {
        reveal(element)
        element.tap()
    }

    /// More, "Workouts".
    private func openList() {
        openFromMore("workouts")
        require(pushDay, "the list")
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testListToDetailToStart() throws {
        try launch(.normal, routes: [Self.sessionPage])
        signInToHome()
        openList()
        require(element(containing: "Parity Tempo Run"), "the other active workout")
        XCTAssertFalse(element(containing: "Parity Old Spin").exists, "archived ones are not asked for")
        snap("140-workouts-list")

        pushDay.tap()
        require(templateStart, "detail")
        require(element(containing: "Bench Press"), "its exercises")
        snap("141-workout-detail")
        tap(templateStart)
        require(app.buttons[AccessibilityID.finishedTab("workout")], "session screen")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/templates/\(Self.pushDayId)/start"])
    }

    func testAssignReplacingAPlannedWorkout() throws {
        try launch(.normal)
        signInToHome()
        openList()
        pushDay.tap()
        let assign = app.buttons[AccessibilityID.templateAssign]
        require(assign, "detail")
        tap(assign)
        let day = app.buttons[AccessibilityID.builderDay("2026-12-22")]
        require(day, "days")
        day.tap()
        snap("142-assign-days")
        let submit = app.buttons[AccessibilityID.assignSubmit]
        tap(submit)

        let replace = app.buttons[AccessibilityID.assignReplace(Self.plannedLiftId)]
        require(replace, "what is planned there")
        XCTAssertTrue(replace.label.contains("Replace: Upper Body Strength"), replace.label)
        XCTAssertTrue(app.buttons[AccessibilityID.assignExtra("2026-12-22")].isSelected, "added unless ticked")
        tap(replace)
        snap("143-assign-conflicts")
        tap(submit)

        let added = app.staticTexts[AccessibilityID.templateAdded]
        require(added, "what was added")
        XCTAssertEqual(added.label, "Added to 1 day · replaced 1 workout")
        snap("144-assigned")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/templates/\(Self.pushDayId)/assign"])
        let sent = try body(writes[0])
        XCTAssertEqual(sent["dates"] as? [String], ["2026-12-22"])
        XCTAssertEqual((sent["replace_ids"] as? [String])?.map { $0.lowercased() }, [Self.plannedLiftId])
    }

    func testStartSheetStartsAnAdHocRun() throws {
        try launch(.normal, routes: [Self.sessionPage])
        signInToHome()
        tap(startButton)
        let run = app.buttons[AccessibilityID.newWorkoutType("run")]
        require(run, "types")
        snap("145-start-sheet")
        run.tap()
        let title = app.textFields[AccessibilityID.builderTitle]
        require(title, "builder")
        XCTAssertEqual(title.value as? String, "Run")
        let replace = app.buttons[AccessibilityID.startReplace(Self.todaysRunId)]
        tap(replace)
        snap("146-start-builder")
        tap(app.buttons[AccessibilityID.startEmpty])

        require(app.buttons[AccessibilityID.finishedTab("workout")], "session screen")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/workouts/start-adhoc"])
        let sent = try body(writes[0])
        XCTAssertEqual((sent["replaces"] as? String)?.lowercased(), Self.todaysRunId)
        let workout = try XCTUnwrap(sent["workout"] as? [String: Any])
        XCTAssertEqual(workout["sport"] as? String, "run")
        XCTAssertEqual((workout["steps"] as? [Any])?.count, 0)
    }

    func testNothingStartsWhileAWorkoutRuns() throws {
        let running = """
            {"session":{"id":"\(Self.runningId)","status":"in_progress","kind":"strength","title":"Leg Day",\
            "sport":null,"events":[{"event":"start","at":"2026-12-22T12:00:00+00:00"}]}}
            """
        try launch(.normal, routes: [UITestRoute("GET /v1/views/active-session", body: running)])
        signInToHome()
        reveal(app.buttons[AccessibilityID.startRunning])
        XCTAssertFalse(startButton.isEnabled)
        XCTAssertTrue(startButton.label.contains("finish or discard"), startButton.label)
        snap("147-start-blocked")

        openList()
        pushDay.tap()
        require(templateStart, "detail")
        XCTAssertFalse(templateStart.isEnabled)
        let link = app.buttons[AccessibilityID.startRunning]
        require(link, "the way to the running workout")
        snap("148-workout-detail-blocked")
        tap(link)
        require(loggerMenu, "the running workout")
        XCTAssertEqual(try recordedWrites().count, 0)
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        signInToHome()
        tap(startButton)
        require(app.buttons[AccessibilityID.newWorkoutType("strength")], "types")
        snap("150-start-sheet-large-text")
        app.buttons[AccessibilityID.startClose].tap()

        openList()
        snap("151-workouts-list-large-text")
        tap(pushDay)
        require(templateStart, "detail")
        snap("152-workout-detail-large-text")
        let assign = app.buttons[AccessibilityID.templateAssign]
        tap(assign)
        require(app.buttons[AccessibilityID.builderDay("2026-12-22")], "days")
        snap("153-assign-large-text")
    }
}
