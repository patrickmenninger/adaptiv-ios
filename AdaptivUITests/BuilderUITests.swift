import XCTest

/// The strength builder: a new workout with the picker, an edit, the question before unsaved changes
/// are lost, and a create whose answer is lost. The rules are tested in AdaptivKit.
final class BuilderUITests: UITestCase {
    private var save: XCUIElement { app.buttons[AccessibilityID.builderSave] }
    private var titleField: XCUIElement { app.textFields[AccessibilityID.builderTitle] }

    private func setField(_ exercise: Int, _ set: Int, _ field: String) -> XCUIElement {
        app.textFields[AccessibilityID.builderSet(exercise, set, field)]
    }

    /// Number pads have no return key.
    private func dismissKeyboard() {
        let done = app.buttons["Done"]
        if app.keyboards.firstMatch.exists, done.exists { done.tap() }
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
    }

    /// Calendar, "+", Strength.
    private func openNewStrengthWorkout() {
        signInToHome()
        openTab("Calendar")
        let add = app.buttons[AccessibilityID.calendarAdd]
        require(add, "new workout button")
        add.tap()
        let strength = app.buttons[AccessibilityID.newWorkoutType("strength")]
        require(strength, "strength")
        strength.tap()
        require(titleField, "builder")
    }

    private func search(_ text: String) {
        let field = app.textFields[AccessibilityID.pickerSearch]
        require(field, "search")
        let clear = app.buttons["Clear search"]
        if clear.exists { clear.tap() }
        focus(field)
        field.typeText(text)
    }

    private func pick(_ name: String) {
        let row = app.buttons[AccessibilityID.pickerRow(name)]
        require(row, name)
        row.tap()
    }

    private func type(_ text: String, into field: XCUIElement) {
        reveal(field)
        focus(field)
        field.typeText(text)
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testCreateWithThePicker() throws {
        let created = try changedAnswer("workout-strength") { _ in }
        try launch(.normal, routes: [workoutRoute(body: created)])
        openNewStrengthWorkout()
        XCTAssertEqual(titleField.value as? String, "Strength")
        snap("100-builder-new")

        let addExercise = app.buttons[AccessibilityID.builderAddExercise]
        reveal(addExercise)
        addExercise.tap()
        search("Bench Press")
        pick("Bench Press")
        search("3/4")
        pick("3/4 Sit-Up")
        snap("101-picker")
        app.buttons[AccessibilityID.pickerAdd].tap()
        requireGone(app.buttons[AccessibilityID.pickerAdd], "picker")

        require(element(containing: "1. Bench Press"), "first exercise")
        require(element(containing: "2. 3/4 Sit-Up"), "second exercise")
        type("60", into: setField(1, 1, "weight"))
        type("8", into: setField(1, 1, "reps"))
        dismissKeyboard()
        let addSet = app.buttons[AccessibilityID.builderAddSet(1)]
        reveal(addSet)
        addSet.tap()
        XCTAssertEqual(setField(1, 2, "weight").value as? String, "60", "a new set copies the last")
        snap("102-builder-exercises")

        reveal(save)
        save.tap()
        require(app.staticTexts["Upper Body Strength"], "the new workout's screen")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/exercises/add-from-catalog", "/v1/workouts/create"])
        let sent = try body(writes[1])
        XCTAssertNil(sent["dates"])
        let workout = try XCTUnwrap(sent["workout"] as? [String: Any])
        XCTAssertEqual(workout["scheduled_date"] as? String, "2026-12-22")
        let exercises = try XCTUnwrap(workout["exercises"] as? [[String: Any]])
        XCTAssertEqual(exercises.count, 2)
        XCTAssertEqual(exercises[0]["rest_s"] as? Int, 150)
        let sets = try XCTUnwrap(exercises[0]["sets"] as? [[String: Any]])
        XCTAssertEqual(sets.map { $0["target_weight_kg"] as? Int }, [60, 60])
        XCTAssertEqual(sets.map { $0["target_reps"] as? Int }, [8, 8])
        XCTAssertNil(sets[0]["id"])
    }

    func testEditThenSave() throws {
        let strength = try changedAnswer("workout-strength") { _ in }
        try openWorkout(routes: [workoutRoute(body: strength)])
        openWorkoutMenu("Edit")
        require(titleField, "builder")
        XCTAssertEqual(titleField.value as? String, "Upper Body Strength")
        reveal(save)
        XCTAssertFalse(save.isEnabled, "nothing changed yet")

        let rest = app.buttons[AccessibilityID.builderRest(1)]
        reveal(rest)
        rest.tap()
        let preset = app.buttons["2:00"]
        require(preset, "rest preset")
        preset.tap()
        snap("103-builder-rest")
        app.buttons[AccessibilityID.restDone].tap()
        requireGone(preset, "rest sheet")
        XCTAssertTrue(rest.label.contains("Rest: 02:00"), rest.label)

        let reps = setField(1, 1, "reps")
        reveal(reps)
        // At the right end, so that the delete key removes the number.
        reps.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        focus(reps)
        reps.typeText(XCUIKeyboardKey.delete.rawValue + "7")
        XCTAssertEqual(reps.value as? String, "7")
        dismissKeyboard()
        snap("104-builder-edit")

        reveal(save)
        save.tap()
        requireGone(save, "builder")
        require(app.buttons[AccessibilityID.workoutStart], "back on the workout")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/workouts/9af27f8b-cae7-4b4c-8b54-7f80e38b4130/revise"])
        let sent = try body(writes[0])
        XCTAssertEqual(sent["expected_revision"] as? Int, 1)
        let workout = try XCTUnwrap(sent["workout"] as? [String: Any])
        XCTAssertEqual(workout["planned_duration_s"] as? Int, 4500)
        XCTAssertEqual(workout["phase_id"] as? String, "0de0c0de-0000-4000-8000-0000000000a2")
        let first = try XCTUnwrap((workout["exercises"] as? [[String: Any]])?.first)
        XCTAssertEqual(first["id"] as? String, "f8874852-8f60-48aa-8c77-f73b7a58d421")
        XCTAssertEqual(first["rest_s"] as? Int, 120)
        let set = try XCTUnwrap((first["sets"] as? [[String: Any]])?.first)
        XCTAssertEqual(set["id"] as? String, "63fc29a1-b006-4ac8-a691-7d496e75d9d9")
        XCTAssertEqual(set["target_reps"] as? Int, 7)
        XCTAssertEqual(set["target_weight_kg"] as? Double, 77.5)
    }

    func testLeavingWithUnsavedChangesAsks() throws {
        try skipInDarkMode()
        try launch(.normal)
        openNewStrengthWorkout()
        let builder = app.navigationBars["New strength workout"]
        // Nothing changed: back leaves at once.
        builder.buttons.element(boundBy: 0).tap()
        let strength = app.buttons[AccessibilityID.newWorkoutType("strength")]
        require(strength, "back on the types")
        XCTAssertFalse(app.alerts.firstMatch.exists)
        strength.tap()

        type(" A\n", into: titleField)
        let back = app.buttons[AccessibilityID.builderBack]
        require(back, "the guarded back button")
        XCTAssertFalse(app.tabBars.buttons["Home"].isHittable, "no tab to switch to")
        // The system's swipe is off.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        require(titleField, "still on the builder")
        XCTAssertFalse(strength.isHittable)

        back.tap()
        let keep = app.alerts.buttons["Keep editing"]
        require(keep, "the question")
        keep.tap()
        requireGone(keep, "question")
        XCTAssertTrue((titleField.value as? String)?.contains("A") == true, "the change is kept")
        back.tap()
        app.alerts.buttons["Discard"].tap()
        require(strength, "back on the types")
        XCTAssertEqual(try recordedWrites().count, 0)
    }

    func testCreateWithALostAnswer() throws {
        try launch(.normal, routes: [UITestRoute("POST /v1/workouts/create", status: 500)])
        openNewStrengthWorkout()
        reveal(save)
        save.tap()
        require(element(containing: "The workout may have been saved. Check the calendar"), "what happened")
        require(titleField, "still on the builder")
        snap("105-builder-create-unsure")
        XCTAssertEqual(try recordedWrites().count, 1, "sent once")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        signInToHome()
        openTab("Calendar")
        app.buttons[AccessibilityID.calendarAdd].tap()
        let strength = app.buttons[AccessibilityID.newWorkoutType("strength")]
        require(strength, "types")
        snap("110-new-workout-large-text")
        reveal(strength)
        strength.tap()
        require(titleField, "builder")
        snap("111-builder-large-text")
        let addExercise = app.buttons[AccessibilityID.builderAddExercise]
        reveal(addExercise)
        addExercise.tap()
        search("Bench Press")
        pick("Bench Press")
        snap("112-picker-large-text")
        app.buttons[AccessibilityID.pickerAdd].tap()
        let reps = setField(1, 1, "reps")
        reveal(reps)
        snap("113-builder-exercise-large-text")
    }
}
