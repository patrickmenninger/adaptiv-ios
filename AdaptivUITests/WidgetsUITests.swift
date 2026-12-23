import XCTest

/// The Widgets page: its preview of the recorded week, and a failed load.
final class WidgetsUITests: UITestCase {
    private var preview: XCUIElement {
        app.descendants(matching: .any).matching(identifier: AccessibilityID.widgetPreview).firstMatch
    }

    private func openWidgets() {
        signIn()
        openFromMore("widgets")
        require(app.navigationBars["Widgets"], "Widgets screen")
    }

    private func requireRecordedWeek() {
        require(preview, "widget preview")
        for text in [
            "27% done, 3.5 of 12.9 hours completed, 9.1 hours left",
            "Run 1.3 of 4.7 hours",
            "Swim 1.0 of 1.8 hours",
        ] {
            XCTAssertTrue(preview.label.contains(text), "The preview lacks \(text): \(preview.label)")
        }
    }

    func testPreview() throws {
        try launch(.normal)
        openWidgets()
        requireRecordedWeek()
        require(element(containing: "The widget updates when you open the app."), "steps")
        snap("260-widgets")
    }

    func testErrorAndRetry() throws {
        try skipInDarkMode()
        // The first request is the one made at sign-in.
        try launch(.normal, routes: [UITestRoute("GET /v1/views/week-summary", status: 500, times: 1)])
        openWidgets()
        require(app.staticTexts["Something went wrong"], "error title")
        XCTAssertFalse(preview.exists)

        retryButton.tap()
        requireRecordedWeek()
        requireGone(retryButton, "Try again")
    }
}
