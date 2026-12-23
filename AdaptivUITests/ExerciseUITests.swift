import XCTest

/// The exercise library, one exercise's page, the form and the records.
final class ExerciseUITests: UITestCase {
    private let squat = "c231f974-e759-4985-8da3-9353832720ec"
    private let bench = "8ed8c354-b763-4f60-a97d-88e1d788187a"
    private let lunge = "5eed0000-0000-4000-8000-000000000001"
    private let added = "00000000-0000-4000-8000-00000000f001"
    private let session = "8719c337-9387-4e26-a7c5-236147028009"
    private let recordSession = "b0ea821c-7ca0-4f9e-936d-b0b8a4880229"

    private var addButton: XCUIElement { app.buttons[AccessibilityID.exercisesAdd] }
    private var archivedToggle: XCUIElement { app.buttons[AccessibilityID.exercisesArchived] }
    private var nameField: XCUIElement { app.textFields[AccessibilityID.exerciseFormName] }
    private var restField: XCUIElement { app.textFields[AccessibilityID.exerciseFormRest] }
    private var saveButton: XCUIElement { app.buttons[AccessibilityID.exerciseFormSave] }
    private var restoreButton: XCUIElement { app.buttons[AccessibilityID.exerciseFormRestore] }
    private var archiveButton: XCUIElement { app.buttons[AccessibilityID.exerciseArchive] }

    private func row(_ id: String) -> XCUIElement { app.buttons[AccessibilityID.exerciseRow(id)] }

    /// Scrolls until the element is also clear of the running workout's bar.
    private func reveal(_ element: XCUIElement) {
        scrollTo(element)
        let bar = app.descendants(matching: .any)[AccessibilityID.activeWorkoutBar].firstMatch
        for _ in 0..<5 where bar.exists && element.frame.maxY > bar.frame.minY {
            drag(up: true)
        }
    }

    private func openFromMore(_ name: String) {
        openTab("More")
        let link = app.buttons[AccessibilityID.moreRow(name)]
        reveal(link)
        link.tap()
    }

    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func type(_ text: String, into field: XCUIElement) {
        require(field, "text field")
        field.tap()
        focus(field)
        field.typeText(text)
    }

    private func object(_ body: String) throws -> NSDictionary {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(body.utf8)) as? NSDictionary)
    }

    /// The recorded squat page with some values of the answer or its exercise changed.
    private func detail(_ change: (inout [String: Any]) -> Void = { _ in }, exercise: [String: Any] = [:]) throws
        -> String
    {
        try changedAnswer("exercise") {
            change(&$0)
            var changed = $0["exercise"] as? [String: Any] ?? [:]
            changed.merge(exercise) { _, new in new }
            $0["exercise"] = changed
        }
    }

    func testLibraryAndExercisePage() throws {
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/exercises/\(squat)", body: try detail { $0["nextCursor"] = "n" }, times: 1)
            ])
        signIn()
        openFromMore("exercises")
        require(row(bench), "bench press")
        XCTAssertTrue(row(bench).label.contains("barbell, Chest"), row(bench).label)
        XCTAssertFalse(row(lunge).exists)
        XCTAssertFalse(archivedToggle.isSelected)
        snap("90-exercises")

        archivedToggle.tap()
        require(row(lunge), "archived exercise")
        XCTAssertTrue(archivedToggle.isSelected)
        XCTAssertTrue(row(lunge).label.hasSuffix("Muscles not set, Archived"), row(lunge).label)
        archivedToggle.tap()
        requireGone(row(lunge), "archived exercise")

        reveal(row(squat))
        row(squat).tap()
        require(element(containing: "From exercise database"), "catalog note")
        require(element(containing: "No description"), "no instructions")
        require(element(containing: "From your logged sets"), "records")
        require(app.buttons[AccessibilityID.recordLine("exercise", "set_volume")], "best set volume")
        snap("91-exercise")

        let older = app.buttons[AccessibilityID.pageOlder]
        reveal(older)
        require(element(containing: "Dates shown in America/New_York."), "timezone")
        older.tap()
        require(element(containing: "No older sessions"), "empty older page")
        let newest = app.buttons[AccessibilityID.pageNewest]
        reveal(newest)
        newest.tap()

        let history = app.buttons[AccessibilityID.exerciseSession(session)]
        require(history, "history row")
        XCTAssertTrue(history.label.contains("Top set: 6 × 100 kg"), history.label)
        reveal(history)
        history.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "finished workout")
        require(element(containing: "Lower Body Strength"), "its title")
    }

    func testAddNameConflictRestoreAndFieldError() throws {
        let conflict = """
            {"error":"conflict","message":"You have an archived exercise named “Parity Archived Lunge”.",
            "archived_exercise_id":"\(lunge)"}
            """
        let refusal = """
            {"error":"bad_request","message":"Please fix the highlighted fields.",
            "details":["Too big: at most 3600 seconds."],"issues":[{"path":["default_rest_s"]}]}
            """
        try launch(
            .normal,
            routes: [
                UITestRoute("POST /v1/exercises/create", status: 409, body: conflict, times: 1),
                UITestRoute("POST /v1/exercises/create", status: 400, body: refusal, times: 1),
            ])
        signIn()
        openFromMore("exercises")
        require(addButton, "add")
        addButton.tap()
        type("Parity Archived Lunge", into: nameField)
        saveButton.tap()
        require(element(containing: "You have an archived exercise named"), "server's sentence")
        require(restoreButton, "restore")
        require(app.buttons[AccessibilityID.exerciseFormShowArchived], "show archived")
        XCTAssertEqual(nameField.value as? String, "Parity Archived Lunge")
        snap("92-exercise-name-conflict")

        restoreButton.tap()
        require(element(containing: "Exercise restored."), "restored")
        requireGone(restoreButton, "restore")

        type("Cable Fly", into: nameField)
        type("90", into: restField)
        saveButton.tap()
        let fieldError = app.staticTexts["Too big: at most 3600 seconds."]
        require(fieldError, "sentence under the field")
        XCTAssertEqual(restField.value as? String, "90")
        snap("93-exercise-field-error")
        type("0", into: restField)
        requireGone(fieldError, "error of an edited field")

        app.buttons[AccessibilityID.exerciseFormCancel].tap()
        let discard = app.alerts.buttons["Discard"]
        require(discard, "asks before discarding")
        discard.tap()
        requireGone(nameField, "form")

        let writes = try recordedWrites()
        XCTAssertEqual(
            writes.map(\.path),
            ["/v1/exercises/create", "/v1/exercises/\(lunge)/restore", "/v1/exercises/create"])
        XCTAssertEqual(writes.dropFirst().first?.body, "{}")
        let sent: [String: Any] = [
            "name": "Cable Fly", "category": "other", "equipment": NSNull(), "default_rest_s": 90,
            "instructions": NSNull(), "primary_muscles": NSNull(), "secondary_muscles": NSNull(),
        ]
        XCTAssertEqual(try object(writes.last?.body ?? ""), sent as NSDictionary)
    }

    func testEditAndArchive() throws {
        let path = "GET /v1/views/exercises/\(squat)"
        try launch(
            .normal,
            routes: [
                UITestRoute(path, fixture: "exercise", times: 1),
                UITestRoute(path, body: try detail(exercise: ["instructions": "Brace first."]), times: 1),
                UITestRoute(path, body: try detail(exercise: ["instructions": "Brace first.", "archived": true])),
            ])
        signIn()
        openFromMore("exercises")
        reveal(row(squat))
        row(squat).tap()

        let edit = app.buttons[AccessibilityID.exerciseEdit]
        reveal(edit)
        edit.tap()
        require(nameField, "form")
        XCTAssertEqual(nameField.value as? String, "Back Squat")
        XCTAssertEqual(restField.value as? String, "180")
        type(
            "Brace first.",
            into: app.descendants(matching: .any)[AccessibilityID.exerciseFormInstructions].firstMatch)
        saveButton.tap()
        requireGone(nameField, "form")
        require(app.staticTexts["Brace first."], "new instructions")

        reveal(archiveButton)
        XCTAssertEqual(archiveButton.label, "Archive Back Squat")
        archiveButton.tap()
        require(app.buttons["Restore Back Squat"], "restore offered")
        require(app.staticTexts["Archived"], "archived chip")
        XCTAssertFalse(app.staticTexts[AccessibilityID.exerciseError].exists)
        snap("94-exercise-archived")

        let writes = try recordedWrites()
        XCTAssertEqual(
            writes.map(\.path), ["/v1/exercises/\(squat)/update", "/v1/exercises/\(squat)/archive"])
        let sent: [String: Any] = [
            "name": "Back Squat", "category": "lower", "equipment": "barbell", "default_rest_s": 180,
            "instructions": "Brace first.", "primary_muscles": ["quadriceps"],
            "secondary_muscles": ["calves", "glutes", "hamstrings", "lower_back"],
        ]
        XCTAssertEqual(try object(writes.first?.body ?? ""), sent as NSDictionary)
        XCTAssertEqual(writes.last?.body, "{}")
    }

    func testUncertainCreateThatWasSaved() throws {
        let saved = try changedAnswer("exercises") {
            var all = $0["exercises"] as? [[String: Any]] ?? []
            all.append([
                "id": added, "name": "Cable Fly", "category": "other", "equipment": NSNull(),
                "default_rest_s": NSNull(), "instructions": NSNull(), "archived": false, "fromCatalog": false,
                "primary_muscles": NSNull(), "secondary_muscles": NSNull(),
            ])
            $0["exercises"] = all
        }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/exercises", fixture: "exercises", times: 1),
                UITestRoute("GET /v1/views/exercises", body: saved),
                UITestRoute("POST /v1/exercises/create", status: 500),
            ])
        signIn()
        openFromMore("exercises")
        require(addButton, "add")
        addButton.tap()
        type("Cable Fly", into: nameField)
        saveButton.tap()
        requireGone(nameField, "form")
        require(element(containing: "Exercise added."), "added")
        require(row(added), "new exercise")
        XCTAssertFalse(element(containing: "The server's answer did not arrive").exists)
        reveal(row(added))
        snap("95-exercise-added")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/exercises/create"])
    }

    func testRecords() throws {
        // The record's workout is not one of the recorded ones.
        try launch(
            .normal,
            routes: [UITestRoute("GET /v1/views/sessions/\(recordSession)", fixture: "session-cardio")])
        signIn()
        openFromMore("records")
        require(element(containing: "Garmin workouts count from Wed, Sep 23, 2026."), "start date")
        let run = app.buttons[AccessibilityID.recordLine("run", "run_5k")]
        require(run, "5K")
        require(element(containing: "Half marathon"), "effort without a result")
        require(element(containing: "These are not Garmin's own records."), "labelled as calculated")
        snap("96-records")
        reveal(run)
        run.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "finished workout")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        signIn()
        openFromMore("records")
        require(app.buttons[AccessibilityID.recordLine("run", "run_5k")], "5K")
        snap("97-records-large-text")
        goBack()

        let exercises = app.buttons[AccessibilityID.moreRow("exercises")]
        reveal(exercises)
        exercises.tap()
        reveal(row(squat))
        row(squat).tap()
        require(element(containing: "From exercise database"), "exercise")
        snap("98-exercise-large-text")
        let edit = app.buttons[AccessibilityID.exerciseEdit]
        reveal(edit)
        edit.tap()
        require(nameField, "form")
        snap("99-exercise-form-large-text")
    }
}
