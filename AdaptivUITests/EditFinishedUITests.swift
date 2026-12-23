import XCTest

/// Changing a finished workout: notes, results, times, a copy and a general workout from it. The rules
/// are tested in AdaptivKit.
final class EditFinishedUITests: UITestCase {
    private let strength = "8719c337-9387-4e26-a7c5-236147028009"
    private let cardio = "685ca086-6617-4688-94cb-bd65abfbd7bf"
    private let watchRun = "5eed0000-0000-4000-8000-000000000042"
    /// What the mock's copy starts.
    private let copied = "00000000-0000-4000-8000-00000000f002"

    private var done: XCUIElement { app.buttons["Done"].firstMatch }
    private var duration: XCUIElement { app.textFields[AccessibilityID.editTimeDuration] }
    private var saveTimes: XCUIElement { app.buttons[AccessibilityID.editTimeSave] }

    private func open(_ id: String, routes: [UITestRoute] = [], largeText: Bool = false) throws {
        try launch(.normal, largeText: largeText, routes: routes)
        signIn()
        openFromMore("history")
        let row = app.buttons[AccessibilityID.historyRow(id)]
        scrollTo(row)
        row.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "finished workout")
    }

    private func tap(_ element: XCUIElement) {
        reveal(element)
        element.tap()
    }

    private func openNotes() {
        tap(app.buttons[AccessibilityID.finishedTab("notes")])
    }

    private func openMenu() {
        let menu = app.navigationBars.buttons.matching(
            NSPredicate(format: "identifier == %@ OR label == %@", AccessibilityID.finishedMenu, "Workout actions")
        ).firstMatch
        require(menu, "workout actions")
        menu.tap()
        require(app.buttons[AccessibilityID.finishedAction("copy")], "the menu")
    }

    private func choose(_ action: String) {
        openMenu()
        let item = app.buttons[AccessibilityID.finishedAction(action)]
        require(item, action)
        item.tap()
    }

    private func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func type(_ text: String, into field: XCUIElement) {
        reveal(field)
        focus(field)
        field.typeText(text)
        done.tap()
    }

    private func requireSaved() {
        let saved = app.staticTexts.matching(
            NSPredicate(format: "identifier == %@ AND label == %@", AccessibilityID.finishedNotesStatus, "Saved")
        ).firstMatch
        require(saved, "Saved")
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    func testNotesAreSavedAndAFailedSaveIsRetried() throws {
        let refusal = #"{"error":"bad_request","message":"The notes were refused."}"#
        try open(
            strength, routes: [UITestRoute("POST /v1/sessions/*/notes", status: 400, body: refusal, times: 1)])
        openNotes()
        let great = app.buttons[AccessibilityID.loggerRating("feeling", 5)]
        require(great, "feeling")
        snap("218-finished-notes")
        tap(great)
        let retry = app.buttons[AccessibilityID.finishedNotesRetry]
        require(element(containing: "The notes were refused."), "why")
        scrollTo(retry)
        XCTAssertTrue(great.isSelected, "what was chosen is kept")
        snap("219-finished-notes-failed")
        tap(retry)
        requireSaved()

        var writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), Array(repeating: "/v1/sessions/\(strength)/notes", count: 2))
        let sent = try body(writes[1])
        XCTAssertEqual(sent["feeling"] as? Int, 5)
        XCTAssertEqual(sent["perceived_effort_rpe"] as? Int, 9, "every field is sent")
        XCTAssertEqual(sent["pain_level"] as? Int, 0)
        XCTAssertTrue(sent["notes"] is NSNull, writes[1].body)

        // Leaving the field sends the text at once.
        type("Felt good", into: anything(AccessibilityID.loggerSessionNotes))
        requireSaved()
        writes = try recordedWrites()
        XCTAssertEqual(try body(try XCTUnwrap(writes.last))["notes"] as? String, "Felt good")
    }

    func testResultsAreEnteredWithEmptyFieldsAsNull() throws {
        let empty = try changedAnswer("session-cardio") { $0["results"] = NSNull() }
        try open(cardio, routes: [UITestRoute("GET /v1/views/sessions/\(cardio)", body: empty)])
        let toggle = app.buttons[AccessibilityID.cardioResultsToggle]
        require(toggle, "results")
        XCTAssertTrue(toggle.label.contains("Enter results"), toggle.label)
        tap(toggle)
        type("45:30", into: app.textFields[AccessibilityID.cardioResult("duration")])
        type("8.5", into: app.textFields[AccessibilityID.cardioResult("distance")])
        let save = app.buttons[AccessibilityID.cardioSaveResults]
        reveal(save)
        snap("220-finished-enter-results")
        save.tap()
        require(element(containing: "Results saved."), "saved")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/\(cardio)/cardio-results"])
        let sent = try body(writes[0])
        XCTAssertEqual(sent["duration_s"] as? Int, 2730)
        XCTAssertEqual(sent["distance_m"] as? Int, 8500)
        XCTAssertTrue(sent["avg_hr_bpm"] is NSNull, writes[0].body)
        XCTAssertTrue(sent["elevation_gain_m"] is NSNull, writes[0].body)
    }

    func testEditingOnlyTheDuration() throws {
        let refusal = #"{"error":"conflict","message":"The end would be in the future."}"#
        try open(
            strength, routes: [UITestRoute("POST /v1/sessions/*/times", status: 409, body: refusal, times: 1)])
        choose("editTime")
        require(duration, "active time")
        XCTAssertEqual(duration.value as? String, "1:06")
        snap("221-finished-edit-time")
        duration.tap()
        focus(duration)
        duration.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "1:10")
        done.tap()
        tap(saveTimes)
        require(element(containing: "The end would be in the future."), "the refusal")
        snap("222-finished-edit-time-refused")
        tap(saveTimes)
        requireGone(saveTimes, "the sheet")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), Array(repeating: "/v1/sessions/\(strength)/times", count: 2))
        let sent = try body(writes[1])
        XCTAssertTrue(sent["started_local"] is NSNull, writes[1].body)
        XCTAssertEqual(sent["active_duration_s"] as? Int, 4200)
    }

    func testCopyOpensTheNewSession() throws {
        // Another workout's answer, so that the new page can be told from the old one.
        try open(cardio, routes: [UITestRoute("GET /v1/views/sessions/\(copied)", fixture: "session-strength")])
        choose("copy")
        let confirm = app.buttons[AccessibilityID.copyConfirm]
        require(confirm, "the question")
        require(element(containing: "Starts a new workout now with the same steps."), "what it does")
        snap("223-finished-copy")
        confirm.tap()
        require(element(containing: "Lower Body Strength"), "the new session")
        snap("224-finished-copied")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/sessions/\(cardio)/copy"])
    }

    /// Saves the filled builder as it is and returns what was sent.
    private func saveTemplate(titled title: String, screenshot: String) throws -> [String: Any] {
        choose("template")
        let field = app.textFields[AccessibilityID.builderTitle]
        require(field, "builder")
        XCTAssertEqual(field.value as? String, title)
        snap(screenshot)
        tap(app.buttons[AccessibilityID.builderSave])
        require(app.buttons[AccessibilityID.templateStart], "the new general workout")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/templates/create"])
        return try XCTUnwrap(try body(writes[0])["workout"] as? [String: Any])
    }

    func testSaveAStrengthWorkoutAsAGeneralOne() throws {
        try open(strength, routes: [UITestRoute("GET /v1/views/templates/*", fixture: "template-strength")])
        let workout = try saveTemplate(titled: "Lower Body Strength", screenshot: "225-finished-as-template")
        XCTAssertEqual(workout["kind"] as? String, "strength")
        let exercises = try XCTUnwrap(workout["exercises"] as? [[String: Any]])
        XCTAssertEqual(exercises.compactMap { $0["rest_s"] as? Int }, [180, 120, 90, 60])
        let sets = try XCTUnwrap(exercises.first?["sets"] as? [[String: Any]])
        XCTAssertEqual(sets.compactMap { $0["target_reps"] as? Int }, [6, 5, 6, 6])
        XCTAssertEqual(sets.first?["target_weight_kg"] as? Int, 100)
        XCTAssertEqual(sets.first?["target_rpe"] as? Double, 8.5)
        XCTAssertTrue(sets.first?["target_reps_max"] is NSNull)
    }

    func testSaveACardioWorkoutAsAGeneralOne() throws {
        try open(cardio, routes: [UITestRoute("GET /v1/views/templates/*", fixture: "template-cardio")])
        let workout = try saveTemplate(titled: "Run Intervals, 6 x 800 m", screenshot: "226-finished-as-template-run")
        XCTAssertEqual(workout["sport"] as? String, "run")
        XCTAssertEqual(workout["planned_duration_s"] as? Int, 3600)
        let steps = try XCTUnwrap(workout["steps"] as? [[String: Any]])
        XCTAssertEqual(steps.compactMap { $0["step_type"] as? String }, ["warmup", "repeat", "cooldown"])
        XCTAssertEqual(steps.first?["distance_m"] as? Int, 2000)
        XCTAssertEqual(steps.dropFirst().first?["repeat_count"] as? Int, 6)
        XCTAssertEqual((steps.dropFirst().first?["children"] as? [Any])?.count, 2)
    }

    func testAGarminRecordingKeepsItsTimes() throws {
        try open(watchRun)
        openMenu()
        XCTAssertFalse(app.buttons[AccessibilityID.finishedAction("editTime")].exists)
        XCTAssertFalse(app.buttons[AccessibilityID.finishedAction("template")].exists)
    }

    func testLargeText() throws {
        try fullRunOnly()
        try open(strength, largeText: true)
        openNotes()
        require(app.buttons[AccessibilityID.loggerRating("feeling", 5)], "notes")
        snap("227-finished-notes-large-text")
        choose("editTime")
        require(duration, "active time")
        snap("228-finished-edit-time-large-text")
    }
}
