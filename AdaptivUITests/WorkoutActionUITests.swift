import XCTest

/// The workout screen's writes: start and discard, reschedule, skip, unskip and delete, a refusal and
/// answers that get lost. The mock does not change after a write, so routes say what is read next.
final class WorkoutActionUITests: UITestCase {
    /// The id the mock gives a session it starts.
    private static let sessionId = "00000000-0000-4000-8000-00000000f002"

    private func strength(_ change: (inout [String: Any], inout [String: Any]) -> Void = { _, _ in }) throws -> String {
        try changedAnswer("workout-strength") { view in
            var workout = view["workout"] as? [String: Any] ?? [:]
            change(&view, &workout)
            view["workout"] = workout
        }
    }

    private func skipped() throws -> String {
        try strength { view, workout in
            workout["status"] = "skipped"
            workout["status_reason"] = "Ill"
            view["menuActions"] = ["unskip", "delete"]
            view["canStart"] = false
        }
    }

    private func typeReason(_ identifier: String, _ text: String) {
        let field = app.textFields[identifier]
        reveal(field)
        focus(field)
        // The return key puts the keyboard away.
        field.typeText(text + "\n")
    }

    func testStartThenDiscard() throws {
        let session: [String: Any] = [
            "id": Self.sessionId, "status": "in_progress", "kind": "strength", "title": "Upper Body Strength",
            "sport": NSNull(), "events": [[String: Any]](),
        ]
        let active = String(
            decoding: try JSONSerialization.data(withJSONObject: ["session": session]), as: UTF8.self)
        try openWorkout(routes: [
            workoutRoute(body: try strength()),
            UITestRoute("GET /v1/views/active-session", body: active),
        ])
        reveal(workoutStart)
        workoutStart.tap()

        let discard = app.buttons[AccessibilityID.sessionDiscard]
        require(discard, "discard button")
        require(element(containing: "Log it in the web app for now."), "hint")
        requireGone(app.buttons[AccessibilityID.activeWorkoutBar], "bar on its own screen")
        snap("93-session-running")
        discard.tap()
        require(element(containing: "Delete this workout and all logged sets? This can't be undone."), "confirmation")
        snap("94-session-discard-confirm")
        app.alerts.buttons["Discard"].tap()
        requireGone(discard, "session screen")
        require(workoutStart, "back on the workout")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/sessions/start", "/v1/sessions/\(Self.sessionId)/discard"])
    }

    func testRescheduleRefusedThenKept() throws {
        let message = "This workout changed since you opened it."
        let refusal = #"{"error":"conflict","message":"\#(message)"}"#
        try openWorkout(routes: [
            workoutRoute(body: try strength()),
            UITestRoute("POST /v1/workouts/*/reschedule", status: 409, body: refusal, times: 1),
        ])
        openWorkoutMenu("Reschedule")
        let day = app.datePickers.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "December", "24")
        ).firstMatch
        require(day, "24 December")
        day.tap()
        typeReason(AccessibilityID.rescheduleReason, "Travel")
        let submit = app.buttons[AccessibilityID.rescheduleSubmit]
        reveal(submit)
        snap("95-reschedule")
        submit.tap()

        require(element(containing: message), "the server's sentence")
        XCTAssertEqual(app.textFields[AccessibilityID.rescheduleReason].value as? String, "Travel")
        snap("96-reschedule-refused")
        reveal(submit)
        submit.tap()
        requireGone(submit, "sheet after saving")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.count, 2)
        for write in writes {
            XCTAssertTrue(write.body.contains("2026-12-24"), write.body)
            XCTAssertTrue(write.body.contains("Travel"), write.body)
            XCTAssertTrue(write.body.contains("\"expected_revision\":1"), write.body)
        }
    }

    func testSkip() throws {
        try openWorkout(routes: [
            workoutRoute(body: try strength(), times: 1), workoutRoute(body: try skipped()),
        ])
        openWorkoutMenu("Skip")
        let submit = app.buttons[AccessibilityID.skipSubmit]
        require(submit, "skip button")
        XCTAssertFalse(submit.isEnabled, "a reason is required")
        typeReason(AccessibilityID.skipReason, "Ill")
        snap("97-skip")
        submit.tap()
        requireGone(submit, "sheet")
        require(element(containing: "Reason: Ill"), "reason on the workout")
        XCTAssertEqual(workoutStatus.label, "Status: Skipped")
        XCTAssertFalse(workoutStart.exists)
        snap("98-workout-skipped")
        XCTAssertEqual(try recordedWrites().count, 1)
    }

    func testUnskip() throws {
        try openWorkout(routes: [
            workoutRoute(body: try skipped(), times: 1), workoutRoute(body: try strength()),
        ])
        require(workoutStatus, "status")
        openWorkoutMenu("Unskip")
        require(workoutStart, "planned again")
        XCTAssertEqual(workoutStatus.label, "Status: Planned")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/workouts/\(Self.homeWorkoutId)/unskip"])
    }

    func testDeleteSaysWhatIsLost() throws {
        let completed = try changedAnswer("workout-completed") { _ in }
        try openWorkout(routes: [workoutRoute(body: completed)])
        require(app.staticTexts["Swim, Endurance"], "title")
        openWorkoutMenu("Delete")
        for paragraph in [
            "Its plan history goes too. This can't be undone.",
            "Your logged session from 21 Dec 2026 will be deleted too.",
            "Its Garmin activity will be unlinked and kept.", "Your coach planned this workout.",
        ] {
            require(app.staticTexts[paragraph], paragraph)
        }
        snap("99-delete-confirm")
        let confirm = app.buttons[AccessibilityID.deleteConfirm]
        reveal(confirm)
        confirm.tap()
        requireHome()
        requireGone(confirm, "sheet")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/workouts/\(Self.homeWorkoutId)/delete"])
        XCTAssertTrue(writes[0].body.contains("\"expected_revision\":"), writes[0].body)
    }

    func testLostAnswerThatWasSaved() throws {
        try openWorkout(routes: [
            workoutRoute(body: try strength(), times: 1), workoutRoute(body: try skipped()),
            UITestRoute("POST /v1/workouts/*/skip", status: 500),
        ])
        openWorkoutMenu("Skip")
        typeReason(AccessibilityID.skipReason, "Ill")
        app.buttons[AccessibilityID.skipSubmit].tap()
        requireGone(app.buttons[AccessibilityID.skipSubmit], "sheet: the reload shows it was saved")
        require(element(containing: "Reason: Ill"), "skipped workout")
        XCTAssertEqual(try recordedWrites().count, 1, "sent once")
    }

    func testLostAnswerThatWasNotSaved() throws {
        try openWorkout(routes: [
            workoutRoute(body: try strength()), UITestRoute("POST /v1/workouts/*/skip", status: 500),
        ])
        openWorkoutMenu("Skip")
        typeReason(AccessibilityID.skipReason, "Ill")
        app.buttons[AccessibilityID.skipSubmit].tap()
        require(element(containing: "Check before trying again."), "error")
        XCTAssertEqual(app.textFields[AccessibilityID.skipReason].value as? String, "Ill")
        XCTAssertEqual(try recordedWrites().count, 1, "sent once")
    }

    func testLostDeleteAnswer() throws {
        try openWorkout(routes: [
            workoutRoute(body: try strength(), times: 1),
            UITestRoute("GET /v1/views/workouts/*", status: 404),
            UITestRoute("POST /v1/workouts/*/delete", status: 500),
        ])
        require(app.staticTexts["Upper Body Strength"], "title")
        openWorkoutMenu("Delete")
        let confirm = app.buttons[AccessibilityID.deleteConfirm]
        reveal(confirm)
        confirm.tap()
        requireHome()
        requireGone(confirm, "sheet")
        XCTAssertEqual(try recordedWrites().count, 1, "sent once")
    }
}
