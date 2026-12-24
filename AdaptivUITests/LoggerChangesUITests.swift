import XCTest

/// Changing the plan during the recorded running session. Nothing but reads and the picker's catalog
/// add may reach the server.
final class LoggerChangesUITests: UITestCase {
    /// The session of "session-live-strength".
    private static let sessionId = "00000000-0000-4000-8000-000000009001"
    /// The first entry of the recorded exercise database.
    private static let added = "3/4 Sit-Up"

    private var bar: XCUIElement { app.buttons[AccessibilityID.activeWorkoutBar] }

    private var runningRoute: UITestRoute {
        let body = """
            {"session":{"id":"\(Self.sessionId)","status":"in_progress","kind":"strength",\
            "title":"Full Body Strength","sport":null,\
            "events":[{"event":"start","at":"2026-12-22T17:00:00+00:00"}]}}
            """
        return UITestRoute("GET /v1/views/active-session", body: body)
    }

    private func openLogger(reset: Bool = true) throws {
        try launch(.normal, reset: reset, routes: [runningRoute])
        if reset { signInToHome() }
        require(bar, "workout bar")
        bar.tap()
        require(loggerMenu, "the logger")
        require(anything(AccessibilityID.loggerAddExercise), "the exercises")
    }

    private func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func button(_ identifier: String) -> XCUIElement { app.buttons[identifier] }

    /// Not `reveal`: a button half behind the tab bar counts as hittable, and the tab bar gets the tap.
    private func tap(_ element: XCUIElement) {
        scrollTo(element)
        element.tap()
    }

    private func type(_ text: String, into identifier: String) {
        let field = anything(identifier)
        scrollTo(field)
        focus(field)
        field.typeText(text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func choose(_ action: String, fromMenu menu: XCUIElement) {
        menu.tap()
        let item = app.buttons[action].firstMatch
        require(item, "\(action) in the menu")
        item.tap()
    }

    private func cardMenu(_ exercise: Int) -> XCUIElement {
        let menu = button(AccessibilityID.loggerMenu(exercise))
        scrollTo(menu)
        return menu
    }

    private func pick(_ name: String) {
        let search = app.textFields[AccessibilityID.pickerSearch]
        require(search, "picker")
        focus(search)
        search.typeText(name)
        let row = button(AccessibilityID.pickerRow(name))
        require(row, "\(name) in the picker")
        row.tap()
    }

    private func requireLabel(_ element: XCUIElement, contains text: String) {
        require(element, text)
        let shown = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: Self.timeout), .completed, element.debugDescription)
    }

    /// Everything written that is not the picker's catalog add.
    private func sessionWrites() throws -> [UITestWrite] {
        try recordedWrites().filter { $0.path != "/v1/exercises/add-from-catalog" }
    }

    func testAnAddedExerciseSurvivesAKill() throws {
        try openLogger()
        tap(button(AccessibilityID.loggerAddExercise))
        pick(Self.added)
        snap("172-logger-changes-picker")
        button(AccessibilityID.pickerAdd).tap()
        requireGone(button(AccessibilityID.pickerAdd), "picker")

        // The new card is last and closed, since the first exercise is not done.
        tap(button(AccessibilityID.loggerClosed(4)))
        type("12", into: AccessibilityID.loggerSet(4, 1, "reps"))
        tap(button(AccessibilityID.loggerSet(4, 1, "check")))
        // Its only set is done, so the card closes again.
        requireLabel(button(AccessibilityID.loggerClosed(4)), contains: "1/1 sets")
        snap("173-logger-changes-added")

        XCTAssertEqual(try sessionWrites().count, 0, "nothing is sent before Finish")

        try openLogger(reset: false)
        let closed = button(AccessibilityID.loggerClosed(4))
        requireLabel(closed, contains: Self.added)
        tap(closed)
        requireLabel(button(AccessibilityID.loggerSet(4, 1, "check")), contains: "done, tap to undo")
        XCTAssertEqual(try sessionWrites().count, 0, "nothing is sent before Finish")

        // An added exercise goes without a reason, after a question.
        choose("Remove exercise", fromMenu: cardMenu(4))
        require(app.alerts.staticTexts["Remove \(Self.added) and its 1 logged set?"], "the question")
        app.alerts.buttons["Remove"].tap()
        requireGone(closed, "the removed exercise")
    }

    func testReplaceAndUndo() throws {
        try openLogger()
        choose("Replace exercise", fromMenu: cardMenu(1))
        pick(Self.added)

        let confirm = button(AccessibilityID.loggerFormConfirm)
        tap(confirm)
        require(element(containing: "Enter a reason."), "a reason is needed")
        type("Rack taken", into: AccessibilityID.loggerFormReason)
        scrollTo(confirm)
        snap("174-logger-changes-replace-reason")
        confirm.tap()

        let removed = button(AccessibilityID.loggerRemoved(1))
        requireLabel(removed, contains: "Replaced with \(Self.added) — Rack taken · 1 logged")
        let replaces = anything(AccessibilityID.loggerReplaces(2))
        requireLabel(replaces, contains: "Replaces Back Squat")
        scrollTo(replaces)
        snap("175-logger-changes-replaced")

        tap(button(AccessibilityID.loggerUndo(1)))
        requireGone(removed, "the replaced line")
        requireGone(replaces, "the replacement")
        XCTAssertEqual(try sessionWrites().count, 0)
    }

    func testRemoveAPlannedSetAndExercise() throws {
        try openLogger()
        choose("Remove set", fromMenu: cardMenu(1))
        let second = app.buttons["Set 2"].firstMatch
        require(second, "the sets in the menu")
        second.tap()
        let confirm = button(AccessibilityID.loggerFormConfirm)
        tap(confirm)
        require(element(containing: "Enter a reason."), "a reason is needed")
        type("Tired", into: AccessibilityID.loggerFormReason)
        tap(confirm)
        let removedSet = anything(AccessibilityID.loggerSet(1, 2, "removed"))
        requireLabel(removedSet, contains: "Set 2 removed — Tired")
        scrollTo(removedSet)
        snap("176-logger-changes-set-removed")
        requireLabel(anything(AccessibilityID.loggerChange(1)), contains: "Removed set · Back Squat · set 2")

        choose("Remove exercise", fromMenu: cardMenu(1))
        type("Knee", into: AccessibilityID.loggerFormReason)
        tap(confirm)
        let removed = button(AccessibilityID.loggerRemoved(1))
        requireLabel(removed, contains: "Removed — Knee")
        scrollTo(removed)
        snap("177-logger-changes-exercise-removed")

        tap(button(AccessibilityID.loggerUndo(1)))
        requireGone(removed, "the removed line")
        // The set is still removed.
        tap(button(AccessibilityID.loggerSet(1, 2, "undo")))
        requireGone(removedSet, "the removed set")
    }

    func testSupersetAndReorder() throws {
        try openLogger()
        tap(button(AccessibilityID.loggerAddExercise))
        pick(Self.added)
        button(AccessibilityID.pickerAdd).tap()
        requireGone(button(AccessibilityID.pickerAdd), "picker")

        // Back Squat and the added one; the other two are a superset already.
        choose("Create superset", fromMenu: loggerMenu)
        let first = button(AccessibilityID.loggerSupersetPick(1))
        require(first, "the superset sheet")
        first.tap()
        button(AccessibilityID.loggerSupersetPick(4)).tap()
        snap("178-logger-changes-create-superset")
        button(AccessibilityID.loggerSupersetSave).tap()

        choose("Reorder exercises", fromMenu: loggerMenu)
        let name = anything(AccessibilityID.loggerReorderName(1))
        requireLabel(name, contains: "Back Squat")
        requireLabel(anything(AccessibilityID.loggerReorderName(2)), contains: Self.added)
        tap(button(AccessibilityID.loggerMoveDown(1)))
        requireLabel(name, contains: "Barbell Row")
        requireLabel(anything(AccessibilityID.loggerReorderName(3)), contains: "Back Squat")
        scrollTo(name)
        snap("179-logger-changes-reorder")
        tap(button(AccessibilityID.loggerReorderDone))

        // The new superset is now the second one. It is opened and taken apart.
        tap(button(AccessibilityID.loggerClosed(3)))
        choose("Remove from superset", fromMenu: cardMenu(3))
        requireGone(element(containing: "Superset B"), "the second superset")
    }

    func testNoteAChange() throws {
        try openLogger()
        choose("Note a change from the plan", fromMenu: loggerMenu)
        let save = button(AccessibilityID.loggerNoteSave)
        require(save, "the note sheet")
        save.tap()
        require(element(containing: "Describe the change."), "a text is needed")
        anything(AccessibilityID.loggerNoteExercise).tap()
        app.buttons["Bench Press"].firstMatch.tap()
        let text = anything(AccessibilityID.loggerNoteText)
        focus(text)
        text.typeText("Stopped early")
        app.buttons["Done"].firstMatch.tap()
        snap("180-logger-changes-note")
        save.tap()

        let change = anything(AccessibilityID.loggerChange(1))
        requireLabel(change, contains: "Reduced weight · Bench Press")
        requireLabel(change, contains: "Stopped early")
        scrollTo(change)
        snap("181-logger-changes-list")
        tap(button(AccessibilityID.loggerChangeDelete(1)))
        requireGone(change, "the note")
        XCTAssertEqual(try recordedWrites().count, 0)
    }
}
