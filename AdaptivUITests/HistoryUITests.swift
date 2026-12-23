import XCTest

/// History and the Garmin activities.
final class HistoryUITests: UITestCase {
    private let swim = "82a88658-24df-4c87-b1be-6bd49a199b6a"
    private let watchRun = "5eed0000-0000-4000-8000-000000000042"
    private let run = "5eed0000-0000-4000-8000-000000000051"
    private let strength = "5eed0000-0000-4000-8000-000000000052"

    private var swimRow: XCUIElement { app.buttons[AccessibilityID.historyRow(swim)] }
    private var runRow: XCUIElement { app.buttons[AccessibilityID.activityRow(run)] }
    private var activitiesLink: XCUIElement { app.buttons[AccessibilityID.historyActivities] }
    private var older: XCUIElement { app.buttons[AccessibilityID.pageOlder] }
    private var newest: XCUIElement { app.buttons[AccessibilityID.pageNewest] }

    private func openHistory() {
        openTab("More")
        let row = app.buttons[AccessibilityID.moreRow("history")]
        require(row, "History row")
        row.tap()
    }

    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    func testListsAndPaging() throws {
        // The newest session is not one of the recorded ones.
        try launch(.normal, routes: [UITestRoute("GET /v1/views/sessions/\(swim)", fixture: "session-cardio")])
        signIn()
        openHistory()
        require(swimRow, "newest session")
        require(element(containing: "Garmin: 3,400 m, 127 bpm"), "linked activity")
        XCTAssertTrue(swimRow.label.contains("Cardio, Completed"), swimRow.label)
        let watch = app.buttons[AccessibilityID.historyRow(watchRun)]
        require(watch, "session from Garmin")
        XCTAssertTrue(watch.label.contains("Cardio, Garmin, Completed"), watch.label)
        snap("60-history")

        swimRow.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "finished workout")
        goBack()

        scrollTo(older)
        older.tap()
        require(element(containing: "No older workouts"), "empty older page")
        snap("61-history-no-older")
        newest.tap()
        require(swimRow, "newest page again")

        require(activitiesLink, "link to the activities")
        activitiesLink.tap()
        require(runRow, "newest activity")
        XCTAssertTrue(runRow.label.contains("3.3 km, 20:10, 139 bpm avg"), runRow.label)
        let lift = app.buttons[AccessibilityID.activityRow(strength)]
        require(lift, "activity without distance and heart rate")
        XCTAssertTrue(lift.label.hasSuffix("40:00"), lift.label)
        XCTAssertFalse(lift.label.contains("bpm"), lift.label)
        snap("62-activities")

        runRow.tap()
        require(element(containing: "No GPS track for this activity"), "the activity")
        goBack()

        scrollTo(older)
        older.tap()
        require(element(containing: "No older activities"), "empty older page")
        newest.tap()
        require(runRow, "newest page again")
    }

    func testErrorsAndEmpty() throws {
        let none = try changedAnswer("activities") {
            $0["rows"] = [Any]()
            $0["nextCursor"] = NSNull()
        }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/history", status: 500, times: 1),
                UITestRoute("GET /v1/views/history/garmin", status: 500),
                UITestRoute("GET /v1/views/activities", body: none),
            ])
        signIn()
        openHistory()
        require(retryButton, "retry")
        snap("63-history-error")
        retryButton.tap()
        require(swimRow, "rows after retry")
        require(element(containing: "Garmin activity details could not be loaded."), "Garmin note")
        XCTAssertFalse(swimRow.label.contains("Garmin:"), swimRow.label)
        snap("64-history-without-garmin")

        activitiesLink.tap()
        require(element(containing: "No Garmin activities yet"), "empty activities")
        snap("65-activities-empty")
    }

    func testLargeTextAndLoading() throws {
        try fullRunOnly()
        try launch(
            .normal, largeText: true, routes: [UITestRoute("GET /v1/views/activities", hang: true)])
        signIn()
        openHistory()
        require(swimRow, "newest session")
        snap("66-history-large-text")
        activitiesLink.tap()
        require(element(containing: "Loading"), "loading activities")
        snap("67-activities-loading")
    }
}
