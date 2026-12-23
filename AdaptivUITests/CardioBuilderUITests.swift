import XCTest

/// The cardio builder: a new run with a repeat and a target, and an edit of the recorded run.
/// The rules are tested in AdaptivKit.
final class CardioBuilderUITests: UITestCase {
    private var save: XCUIElement { app.buttons[AccessibilityID.builderSave] }
    private var titleField: XCUIElement { app.textFields[AccessibilityID.builderTitle] }

    private func stepButton(_ step: String, _ field: String) -> XCUIElement {
        app.buttons[AccessibilityID.builderStep(step, field)]
    }

    private func stepField(_ step: String, _ field: String) -> XCUIElement {
        app.textFields[AccessibilityID.builderStep(step, field)]
    }

    private func tap(_ element: XCUIElement) {
        reveal(element)
        element.tap()
    }

    /// One key at a time, as the time fields rewrite their text after each one. Number pads have no
    /// return key, so the keyboard is closed afterwards.
    private func type(_ text: String, into field: XCUIElement) {
        reveal(field)
        focus(field)
        for character in text { field.typeText(String(character)) }
        let done = app.buttons["Done"]
        if done.exists { done.tap() }
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
    }

    private func openNewRun() {
        signInToHome()
        openTab("Calendar")
        let add = app.buttons[AccessibilityID.calendarAdd]
        require(add, "new workout button")
        add.tap()
        let run = app.buttons[AccessibilityID.newWorkoutType("run")]
        require(run, "run")
        run.tap()
        require(titleField, "builder")
    }

    private func sentWorkout(_ write: UITestWrite) throws -> (body: [String: Any], steps: [[String: Any]]) {
        let body = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
        let workout = try XCTUnwrap(body["workout"] as? [String: Any])
        return (body, try XCTUnwrap(workout["steps"] as? [[String: Any]]))
    }

    func testCreateARunWithARepeat() throws {
        let created = try changedAnswer("workout-cardio") { _ in }
        try launch(.normal, routes: [workoutRoute(body: created)])
        openNewRun()
        XCTAssertEqual(titleField.value as? String, "Run")
        snap("120-cardio-new")

        tap(app.buttons[AccessibilityID.builderAddRepeat])
        tap(stepButton("1", "addChild"))
        type("300", into: stepField("1.1", "duration"))
        XCTAssertEqual(stepField("1.1", "duration").value as? String, "3:00")
        tap(stepButton("1.1", "addTarget"))
        type("4", into: stepField("1.1", "target.1.low"))
        type("5", into: stepField("1.1", "target.1.high"))
        snap("121-cardio-step")
        reveal(app.staticTexts[AccessibilityID.builderTotal])
        XCTAssertEqual(app.staticTexts[AccessibilityID.builderTotal].label, "Total: 6:00")
        snap("122-cardio-preview")

        tap(save)
        require(app.staticTexts["Run Intervals, 6 x 800 m"], "the new workout's screen")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/workouts/create"])
        let steps = try sentWorkout(writes[0]).steps
        XCTAssertEqual(steps.count, 1)
        XCTAssertEqual(steps[0]["repeat_count"] as? Int, 2)
        let child = try XCTUnwrap((steps[0]["children"] as? [[String: Any]])?.first)
        XCTAssertEqual(child["duration_s"] as? Int, 180)
        let target = try XCTUnwrap((child["targets"] as? [[String: Any]])?.first)
        XCTAssertEqual(target["metric"] as? String, "hr_zone")
        XCTAssertEqual(target["low"] as? Int, 4)
        XCTAssertEqual(target["high"] as? Int, 5)
    }

    func testEditThenSave() throws {
        let cardio = try changedAnswer("workout-cardio") { _ in }
        try openWorkout(routes: [workoutRoute(body: cardio)])
        openWorkoutMenu("Edit")
        require(titleField, "builder")
        XCTAssertEqual(titleField.value as? String, "Run Intervals, 6 x 800 m")
        reveal(save)
        XCTAssertFalse(save.isEnabled, "nothing changed yet")

        tap(stepButton("2", "more"))
        XCTAssertEqual(stepField("2", "count").value as? String, "7")
        snap("123-cardio-edit")

        tap(save)
        requireGone(save, "builder")
        require(app.buttons[AccessibilityID.workoutStart], "back on the workout")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/workouts/7e63774f-8d21-4515-951c-f65cd1a66fbb/revise"])
        let (body, steps) = try sentWorkout(writes[0])
        XCTAssertEqual(body["expected_revision"] as? Int, 1)
        XCTAssertEqual(
            steps.map { $0["id"] as? String },
            [
                "1679734b-0aca-4381-a923-bf65db8e0aeb", "8ab39d37-14e2-4710-8243-f6e800cb2a36",
                "3c84ee58-7b20-4c20-997a-bcbe0fdfaab4",
            ])
        XCTAssertEqual(steps[0]["distance_m"] as? Int, 2000)
        XCTAssertEqual(steps[1]["repeat_count"] as? Int, 7)
        let child = try XCTUnwrap((steps[1]["children"] as? [[String: Any]])?.first)
        XCTAssertEqual(child["id"] as? String, "ac0972e8-c18f-4bd3-9d62-6faae0e843cc")
        XCTAssertEqual(child["distance_m"] as? Int, 800)
        let pace = try XCTUnwrap((child["targets"] as? [[String: Any]])?.first)
        XCTAssertEqual(pace["low"] as? Int, 180)
        XCTAssertEqual(pace["high"] as? Int, 190)
    }

    func testLargeText() throws {
        try fullRunOnly()
        let cardio = try changedAnswer("workout-cardio") { _ in }
        try openWorkout(largeText: true, routes: [workoutRoute(body: cardio)])
        openWorkoutMenu("Edit")
        require(titleField, "builder")
        snap("130-cardio-large-text")
        reveal(stepButton("1", "header"))
        stepButton("1", "header").tap()
        reveal(stepField("1", "distance"))
        snap("131-cardio-step-large-text")
        reveal(stepField("2", "count"))
        snap("132-cardio-repeat-large-text")
    }
}
