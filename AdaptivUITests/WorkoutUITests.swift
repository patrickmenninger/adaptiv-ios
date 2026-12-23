import XCTest

/// The workout screen: what it shows for each kind of workout, its loading failures and large text.
final class WorkoutUITests: UITestCase {
    func testStrengthWorkout() throws {
        let strength = try changedAnswer("workout-strength") { _ in }
        try openWorkout(routes: [workoutRoute(body: strength)])
        require(app.staticTexts["Upper Body Strength"], "title")
        require(element(containing: "Strength • 22 Dec 2026 6:30 AM"), "date")
        XCTAssertEqual(workoutStatus.label, "Status: Planned")
        require(workoutStart, "start button")
        require(element(containing: "Planned volume (calculated): 5,925 kg"), "volume")
        snap("80-workout-strength-top")

        scrollTo(element(containing: "Set 1, 6–8 reps @ 77.5 kg · RPE 8"))
        require(element(containing: "Rest 2:30"), "rest")
        snap("81-workout-strength-sets")

        scrollTo(element(containing: "Sets per muscle."))
        snap("82-workout-strength-muscles")

        let history = app.buttons[AccessibilityID.workoutHistory]
        reveal(history)
        history.tap()
        require(element(containing: "No changes since creation."), "history")
    }

    func testCardioWorkout() throws {
        let cardio = try changedAnswer("workout-cardio") { _ in }
        try openWorkout(routes: [workoutRoute(body: cardio)])
        require(app.staticTexts["Run Intervals, 6 x 800 m"], "title")
        require(element(containing: "Wed 23 Dec · 6:00 PM"), "date")
        require(app.buttons[AccessibilityID.workoutEdit], "edit button")
        XCTAssertTrue(workoutStart.isHittable, "pinned start button")
        require(element(containing: "Time, estimated, 1:00:00"), "planned time")
        snap("83-workout-cardio-top")

        scrollTo(element(containing: "Repeat × 6"))
        require(element(containing: "Pace 3:00–3:10 /km"), "target")
        snap("84-workout-cardio-steps")

        // The last content ends above the pinned bar.
        let history = app.buttons[AccessibilityID.workoutHistory]
        reveal(history)
        for _ in 0..<3 { drag(up: true) }
        XCTAssertLessThanOrEqual(history.frame.maxY, workoutStart.frame.minY, "history is under the bar")
        snap("85-workout-cardio-end")

        app.buttons[AccessibilityID.workoutEdit].tap()
        require(element(containing: "Editing a workout comes in a later update."), "edit screen")
    }

    func testCompletedWorkout() throws {
        let completed = try changedAnswer("workout-completed") { _ in }
        try openWorkout(routes: [
            workoutRoute(body: completed), UITestRoute("GET /v1/views/sessions/*", fixture: "session-cardio"),
        ])
        require(app.staticTexts["Swim, Endurance"], "title")
        XCTAssertEqual(workoutStatus.label, "Status: Completed")
        XCTAssertFalse(workoutStart.exists)
        let linked = app.buttons[AccessibilityID.workoutLinked]
        reveal(linked)
        XCTAssertTrue(linked.label.contains("3,400 m · 1:01:40 · avg 127 bpm"), linked.label)
        snap("86-workout-completed")

        let session = app.buttons.matching(
            NSPredicate(format: "label == %@", "Session 2026-12-21, Completed")
        ).firstMatch
        reveal(session)
        session.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "finished workout page")
        XCTAssertFalse(app.buttons[AccessibilityID.sessionDiscard].exists)
        XCTAssertFalse(app.staticTexts["Workout in progress"].exists)
    }

    func testNotFoundAndLoadError() throws {
        try openWorkout(routes: [UITestRoute("GET /v1/views/workouts/*", status: 404)])
        require(app.staticTexts["Not found"], "not found")
        XCTAssertFalse(retryButton.exists)
        snap("88-workout-not-found")

        let strength = try changedAnswer("workout-strength") { _ in }
        try openWorkout(routes: [
            UITestRoute("GET /v1/views/workouts/*", status: 500, times: 1), workoutRoute(body: strength),
        ])
        require(app.staticTexts["Something went wrong"], "error title")
        retryButton.tap()
        require(app.staticTexts["Upper Body Strength"], "workout after retrying")
    }

    func testLargeText() throws {
        try fullRunOnly()
        let cardio = try changedAnswer("workout-cardio") { _ in }
        try openWorkout(largeText: true, routes: [workoutRoute(body: cardio)])
        require(workoutStart, "start button")
        XCTAssertTrue(workoutStart.isHittable)
        snap("89-workout-large-top")
        scrollTo(element(containing: "Repeat × 6"))
        reveal(app.buttons[AccessibilityID.workoutHistory])
        snap("90-workout-large-end")

        let strength = try changedAnswer("workout-strength") { _ in }
        try openWorkout(largeText: true, routes: [workoutRoute(body: strength)])
        require(workoutStart, "start button")
        snap("91-workout-large-strength")
        reveal(element(containing: "Set 1, 6–8 reps @ 77.5 kg · RPE 8"))
        snap("92-workout-large-sets")
    }
}
