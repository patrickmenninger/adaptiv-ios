import XCTest

/// Home: the page, its loading and failure states, gaps in the data, the workout in progress and
/// large text.
final class HomeUITests: UITestCase {
    private static let liftId = "40de002f-f8b4-4901-9dbc-ba43e5992124"
    private static let sessionId = "00000000-0000-4000-8000-0000000000aa"

    private var recovery: XCUIElement { app.buttons[AccessibilityID.recoveryHero] }
    private var reviewRow: XCUIElement { app.buttons[AccessibilityID.reviewRow] }
    private var liftRow: XCUIElement { app.buttons[AccessibilityID.todayRow(Self.liftId)] }
    private var bar: XCUIElement { app.buttons[AccessibilityID.activeWorkoutBar] }

    func testPage() throws {
        // Today's workout is not a recorded one, so it is given the recorded strength workout.
        try launch(.normal, routes: [UITestRoute("GET /v1/views/workouts/*", fixture: "workout-strength")])
        signInToHome()
        require(element(containing: ", Alex"), "greeting")
        require(recovery, "recovery")
        XCTAssertTrue(recovery.label.contains("Garmin sleep score 75 out of 100, Fair"), recovery.label)
        require(liftRow, "today's strength workout")
        require(reviewRow, "review row")
        XCTAssertTrue(reviewRow.label.contains("4 Garmin activities to review"), reviewRow.label)
        XCTAssertFalse(bar.exists)
        snap("40-home-top")

        scrollTo(element(containing: "Lifting: 0 of 3"))
        snap("41-home-week")
        scrollTo(element(containing: "Olympic-distance tune-up race"))
        snap("42-home-goal")

        scrollTo(liftRow)
        liftRow.tap()
        require(app.staticTexts["Upper Body Strength"], "workout screen")
    }

    func testLoadingThenErrorAndRetry() throws {
        try launch(.normal, routes: [UITestRoute("GET /v1/views/home", hang: true)])
        signIn()
        require(element(containing: "Loading"), "loading placeholder")
        snap("43-home-loading")

        try launch(.normal, routes: [UITestRoute("GET /v1/views/home", status: 500, times: 1)])
        signIn()
        require(app.staticTexts["Something went wrong"], "error title")
        snap("44-home-error")
        retryButton.tap()
        requireHome()
    }

    func testSavedCopyWhenTheRefreshFails() throws {
        try launch(.normal)
        signInToHome()

        try launch(.offline, reset: false, staleCache: true)
        require(element(containing: "Showing saved data"), "saved-copy notice")
        require(element(containing: "could not be reached"), "reason")
        require(liftRow, "saved workout")
        snap("45-home-saved-copy")
    }

    func testMissingDataEmptyDayAndKeyNotice() throws {
        let home = try changedAnswer("home") { view in
            view["todays"] = [[String: Any]]()
            view["night"] = NSNull()
            view["goal"] = NSNull()
            view["keyNotice"] = ["state": "soon", "message": "Your Garmin key expires in 5 days."]
            var recovery = view["recovery"] as? [String: Any] ?? [:]
            recovery["sleepScore"] = NSNull()
            recovery["sleepDuration_s"] = NSNull()
            recovery["hrv_ms"] = NSNull()
            view["recovery"] = recovery
        }
        let review = try changedAnswer("garmin-review") { $0["items"] = [[String: Any]]() }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/home", body: home),
                UITestRoute("GET /v1/views/home/garmin-review", body: review),
            ])
        signInToHome()
        require(recovery, "recovery")
        XCTAssertTrue(recovery.label.contains("Garmin sleep score: no data"), recovery.label)
        require(element(containing: "No workouts planned today"), "empty day")
        require(element(containing: "Your Garmin key expires"), "key notice")
        XCTAssertFalse(reviewRow.exists)
        snap("46-home-missing-data")

        app.buttons[AccessibilityID.keyNoticeDismiss].tap()
        requireGone(element(containing: "Your Garmin key expires"), "key notice")
        let plan = app.buttons["Plan a workout"]
        scrollTo(plan)
        plan.tap()
        require(element(containing: "Planning a workout comes in a later update."), "new workout screen")

        let noData = try changedAnswer("home") { view in
            view["recovery"] = ["state": "no_data"]
            view["night"] = NSNull()
        }
        try launch(.normal, routes: [UITestRoute("GET /v1/views/home", body: noData)])
        signInToHome()
        require(element(containing: "Connect Garmin in Integrations"), "no recovery data")
        snap("47-home-no-recovery")
    }

    func testWorkoutInProgress() throws {
        let started = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-754))
        let home = try changedAnswer("home") { view in
            var todays = view["todays"] as? [[String: Any]] ?? []
            todays[0]["status"] = "in_progress"
            todays[0]["sessionId"] = Self.sessionId
            todays[0]["startedAt"] = started
            todays[0]["exercisesDone"] = ["done": 2, "total": 6]
            view["todays"] = todays
            view["underway"] = 1
            view["activeSessionId"] = Self.sessionId
        }
        let session: [String: Any] = [
            "id": Self.sessionId, "status": "in_progress", "kind": "strength", "title": "Upper Body Strength",
            "sport": NSNull(), "events": [["event": "start", "at": started]],
        ]
        let active = String(
            decoding: try JSONSerialization.data(withJSONObject: ["session": session]), as: UTF8.self)
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/home", body: home),
                UITestRoute("GET /v1/views/active-session", body: active),
            ])
        signInToHome()
        require(bar, "workout bar")
        XCTAssertTrue(bar.label.contains("Workout in progress: Upper Body Strength"), bar.label)
        require(liftRow, "running workout")
        XCTAssertTrue(liftRow.label.contains("in progress"), liftRow.label)
        XCTAssertTrue(liftRow.label.contains("2 of 6 done"), liftRow.label)
        snap("48-home-in-progress")

        openTab("More")
        require(bar, "workout bar on More")
        bar.tap()
        require(element(containing: "Log it in the web app for now."), "workout in progress screen")
        require(app.buttons[AccessibilityID.sessionDiscard], "discard button")
        requireGone(bar, "workout bar on its own screen")
        snap("49-workout-in-progress")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        signInToHome()
        require(recovery, "recovery")
        snap("50-home-large-text-top")
        scrollTo(element(containing: "Swim: 3,400"))
        snap("51-home-large-text-week")
        scrollTo(element(containing: "Olympic-distance tune-up race"))
        snap("52-home-large-text-goal")
    }
}
