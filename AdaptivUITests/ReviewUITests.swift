import XCTest

/// The Garmin review sheet and what it writes.
final class ReviewUITests: UITestCase {
    private static let runId = "5eed0000-0000-4000-8000-000000000051"
    private static let liftPlanId = "9af27f8b-cae7-4b4c-8b54-7f80e38b4130"
    private static let runPlanId = "3f87add7-281b-4165-a0e9-3c99290bc998"

    private var reviewRow: XCUIElement { app.buttons[AccessibilityID.reviewRow] }
    private var closeButton: XCUIElement { app.buttons[AccessibilityID.reviewClose] }

    private func openRun() {
        require(reviewRow, "review row")
        scrollTo(reviewRow)
        reviewRow.tap()
        let run = app.buttons[AccessibilityID.reviewItem(Self.runId)]
        require(run, "run in the list")
        run.tap()
        require(app.buttons[AccessibilityID.reviewAdd], "actions")
    }

    func testAddAsWorkoutAndNotAWorkout() throws {
        try launch(.normal)
        signInToHome()
        require(reviewRow, "review row")
        scrollTo(reviewRow)
        reviewRow.tap()
        let run = app.buttons[AccessibilityID.reviewItem(Self.runId)]
        require(run, "run in the list")
        snap("53-review-list")
        run.tap()
        require(element(containing: "3.3 km · 20:10 · avg 139 bpm"), "summary")
        snap("54-review-detail")

        app.buttons[AccessibilityID.reviewAdd].tap()
        requireGone(closeButton, "sheet after adding")
        requireHome()
        var writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/activities/\(Self.runId)/add-workout"])
        XCTAssertEqual(writes.first?.body, "{}")

        openRun()
        let dismiss = app.buttons[AccessibilityID.reviewDismiss]
        dismiss.tap()
        requireGone(closeButton, "sheet after dismissing")
        writes = try recordedWrites()
        XCTAssertEqual(writes.last?.path, "/v1/activities/\(Self.runId)/dismiss")
        XCTAssertEqual(writes.count, 2)
    }

    func testRefusalThenReplace() throws {
        let message = "That workout is no longer planned."
        try launch(
            .normal,
            routes: [
                UITestRoute(
                    "POST /v1/activities/*/complete", status: 409,
                    body: #"{"error":"conflict","message":"That workout is no longer planned."}"#)
            ])
        signInToHome()
        openRun()
        app.buttons[AccessibilityID.reviewComplete(Self.runPlanId)].tap()
        require(element(containing: message), "server's message")
        require(closeButton, "sheet stays open")
        snap("55-review-conflict")

        app.buttons[AccessibilityID.reviewReplace].tap()
        let option = app.buttons[AccessibilityID.reviewOption(Self.liftPlanId)]
        require(option, "planned workout to replace")
        option.tap()
        require(element(containing: "will be marked skipped"), "explanation")
        let confirm = app.buttons[AccessibilityID.reviewConfirmReplace]
        require(confirm, "confirm button")
        if !confirm.isHittable { drag(up: true) }
        snap("56-review-replace")
        confirm.tap()
        requireGone(closeButton, "sheet after replacing")

        let writes = try recordedWrites()
        XCTAssertEqual(
            writes.map(\.path),
            ["/v1/activities/\(Self.runId)/complete", "/v1/activities/\(Self.runId)/replace"])
        XCTAssertEqual(writes.last?.body, "{\"planned_workout_id\":\"\(Self.liftPlanId)\"}")
    }
}
