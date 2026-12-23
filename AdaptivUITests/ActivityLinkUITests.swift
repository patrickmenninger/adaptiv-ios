import XCTest

/// The activity page's "Linked workout" section and what it writes.
final class ActivityLinkUITests: UITestCase {
    /// A candidate plan and two workouts to replace; not linked.
    private let runId = "5eed0000-0000-4000-8000-000000000051"
    /// One workout to replace; not linked.
    private let liftId = "5eed0000-0000-4000-8000-000000000052"
    private let runPlan = "5f26c4a6-4697-4a26-90fe-5e4cc8b3991a"
    private let spinPlan = "5eed0000-0000-4000-8000-000000000036"
    private let session = "00000000-0000-4000-8000-00000000f002"

    private var linkError: XCUIElement { app.staticTexts[AccessibilityID.linkError] }

    private func openActivities() {
        openTab("More")
        let history = app.buttons[AccessibilityID.moreRow("history")]
        require(history, "History row")
        history.tap()
        let activities = app.buttons[AccessibilityID.historyActivities]
        require(activities, "link to the activities")
        activities.tap()
    }

    private func open(_ id: String) {
        let row = app.buttons[AccessibilityID.activityRow(id)]
        reveal(row)
        row.tap()
    }

    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Scrolls until the element is also clear of the running workout's bar.
    private func reveal(_ element: XCUIElement) {
        scrollTo(element)
        let bar = app.descendants(matching: .any)[AccessibilityID.activeWorkoutBar].firstMatch
        for _ in 0..<5 where bar.exists && element.frame.maxY > bar.frame.minY {
            drag(up: true)
        }
    }

    private func tap(_ identifier: String) {
        let button = app.buttons[identifier]
        reveal(button)
        button.tap()
    }

    private func path(_ id: String) -> String { "GET /v1/views/activities/\(id)" }

    /// A link as the server sends it; `source` adds the session.
    private func link(_ status: String, source: String? = nil, origin: String = "coach") -> [String: Any] {
        var link: [String: Any] = [
            "id": "00000000-0000-4000-8000-00000000f004", "status": status, "link_source": "auto",
            "match_score": 0.82, "linked_by_sync": false, "session": NSNull(),
            "plan": ["id": runPlan, "title": "Easy Run, Zone 2", "scheduled_date": "2026-12-22", "origin": origin],
        ]
        if let source {
            link["session"] = [
                "id": session, "title": "Easy Run, Zone 2", "started_at": "2026-12-22T05:20:00+00:00",
                "source": source,
            ]
        }
        return link
    }

    private func activity(_ fixture: String, link: [String: Any], dismissed: Bool = false) throws -> String {
        try changedAnswer(fixture) {
            $0["link"] = link
            $0["dismissed"] = dismissed
        }
    }

    func testSuggestedConfirmThenUnlink() throws {
        try launch(
            .normal,
            routes: [
                UITestRoute(path(runId), body: try activity("activity-no-gps", link: link("suggested")), times: 1),
                UITestRoute(
                    path(runId), body: try activity("activity-no-gps", link: link("confirmed", source: "garmin")),
                    times: 1),
            ])
        signIn()
        openActivities()
        open(runId)
        require(element(containing: "Suggested match"), "suggestion")
        require(element(containing: "Score 82%"), "score")
        reveal(app.buttons[AccessibilityID.linkConfirm])
        require(app.buttons[AccessibilityID.linkReject], "reject")
        require(app.buttons[AccessibilityID.reviewAdd], "review actions")
        snap("80-link-suggested")

        tap(AccessibilityID.linkConfirm)
        require(element(containing: "Confirmed"), "confirmed")
        requireGone(app.buttons[AccessibilityID.linkConfirm], "confirm")
        XCTAssertFalse(app.buttons[AccessibilityID.reviewAdd].exists)

        tap(AccessibilityID.linkUnlink)
        require(element(containing: "Unlink returns Easy Run, Zone 2 to planned."), "explanation")
        reveal(app.buttons[AccessibilityID.linkUnlinkConfirm])
        XCTAssertEqual(try recordedWrites().count, 1)
        snap("81-link-unlink")
        tap(AccessibilityID.linkUnlinkConfirm)
        require(app.staticTexts["Not linked"], "unlinked")
        XCTAssertFalse(linkError.exists)

        let writes = try recordedWrites()
        XCTAssertEqual(
            writes.map(\.path), ["/v1/activities/\(runId)/confirm-link", "/v1/activities/\(runId)/unlink"])
        XCTAssertEqual(writes.map(\.body), ["{}", "{}"])
    }

    func testLinkByHandAndReplace() throws {
        let added = try activity("activity-no-hr", link: link("confirmed", source: "garmin", origin: "garmin"))
        try launch(
            .normal,
            routes: [
                UITestRoute(path(runId), fixture: "activity-no-gps", times: 1),
                UITestRoute(
                    path(runId), body: try activity("activity-no-gps", link: link("confirmed", source: "logged"))),
                UITestRoute(path(liftId), fixture: "activity-no-hr", times: 1),
                UITestRoute(path(liftId), body: added),
                UITestRoute("GET /v1/views/sessions/\(session)", fixture: "session-cardio"),
            ])
        signIn()
        openActivities()
        open(runId)
        let option = app.buttons[AccessibilityID.linkOption(runPlan)]
        reveal(option)
        require(element(containing: "Easy Run, Zone 2, planned 6:00 PM"), "option label")
        XCTAssertFalse(app.buttons[AccessibilityID.linkSubmit].isEnabled)
        option.tap()
        XCTAssertTrue(option.isSelected)
        reveal(app.buttons[AccessibilityID.linkSubmit])
        snap("82-link-picker")
        tap(AccessibilityID.linkSubmit)
        require(element(containing: "Confirmed"), "linked")

        let title = app.buttons[AccessibilityID.linkWorkout]
        reveal(title)
        title.tap()
        require(app.buttons[AccessibilityID.finishedTab("workout")], "the session")
        goBack()
        goBack()

        open(liftId)
        tap(AccessibilityID.reviewReplace)
        tap(AccessibilityID.reviewOption(spinPlan))
        require(element(containing: "will be marked skipped, replaced by Strength"), "explanation")
        reveal(app.buttons[AccessibilityID.reviewConfirmReplace])
        snap("83-link-replace")
        tap(AccessibilityID.reviewConfirmReplace)
        require(element(containing: "Confirmed"), "replaced")
        XCTAssertFalse(linkError.exists)

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/activities/\(runId)/link", "/v1/activities/\(liftId)/replace"])
        let sent = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data((writes.first?.body ?? "").utf8)) as? [String: Any])
        XCTAssertEqual(sent["target"] as? [String: String], ["type": "plan", "id": runPlan])
        XCTAssertEqual(writes.last?.body, "{\"planned_workout_id\":\"\(spinPlan)\"}")
    }

    func testDismissedAndUndo() throws {
        var mark = link("rejected")
        mark["plan"] = NSNull()
        try launch(
            .normal,
            routes: [
                UITestRoute(path(liftId), body: try activity("activity-no-hr", link: mark, dismissed: true), times: 1)
            ])
        signIn()
        openActivities()
        open(liftId)
        require(element(containing: "Not linked (marked as not a workout)"), "dismissed")
        require(element(containing: "No workouts on this day."), "no candidates")
        XCTAssertFalse(app.buttons[AccessibilityID.reviewDismiss].exists)
        XCTAssertFalse(app.buttons[AccessibilityID.linkRemoveRejection].exists)
        tap(AccessibilityID.linkUndo)
        require(element(containing: "Removing the mark puts this activity back in review"), "explanation")
        reveal(app.buttons[AccessibilityID.linkUndoConfirm])
        snap("84-link-dismissed")
        tap(AccessibilityID.linkUndoConfirm)
        require(app.staticTexts["Not linked"], "back in review")
        require(app.buttons[AccessibilityID.reviewDismiss], "not a workout offered again")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/activities/\(liftId)/unlink"])
    }

    func testConflictAndUncertainWrites() throws {
        let message = "This activity is already linked to a workout."
        var mark = link("rejected")
        mark["plan"] = NSNull()
        try launch(
            .normal,
            routes: [
                UITestRoute(path(runId), fixture: "activity-no-gps", times: 1),
                UITestRoute(
                    path(runId), body: try activity("activity-no-gps", link: link("confirmed", source: "logged"))),
                UITestRoute(
                    "POST /v1/activities/\(runId)/add-workout", status: 409,
                    body: #"{"error":"conflict","message":"This activity is already linked to a workout."}"#),
                // The first load and the read after the write that did nothing.
                UITestRoute(path(liftId), fixture: "activity-no-hr", times: 2),
                UITestRoute(path(liftId), body: try activity("activity-no-hr", link: mark, dismissed: true)),
                UITestRoute("POST /v1/activities/\(liftId)/add-workout", status: 500),
                UITestRoute("POST /v1/activities/\(liftId)/dismiss", status: 500),
            ])
        signIn()
        openActivities()
        open(runId)
        tap(AccessibilityID.reviewAdd)
        require(element(containing: message), "server's sentence")
        require(element(containing: "Confirmed"), "reloaded state")
        requireGone(app.buttons[AccessibilityID.reviewAdd], "actions of the old state")
        reveal(linkError)
        snap("85-link-conflict")
        goBack()

        open(liftId)
        tap(AccessibilityID.reviewAdd)
        require(element(containing: "The server's answer did not arrive"), "not saved")
        tap(AccessibilityID.reviewDismiss)
        require(element(containing: "Not linked (marked as not a workout)"), "saved after all")
        XCTAssertFalse(linkError.exists)

        XCTAssertEqual(
            try recordedWrites().map(\.path),
            [
                "/v1/activities/\(runId)/add-workout", "/v1/activities/\(liftId)/add-workout",
                "/v1/activities/\(liftId)/dismiss",
            ])
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(
            .normal, largeText: true,
            routes: [UITestRoute(path(runId), body: try activity("activity-no-gps", link: link("suggested")))])
        signIn()
        openActivities()
        open(runId)
        reveal(app.buttons[AccessibilityID.linkConfirm])
        snap("86-link-large-text")
    }
}
