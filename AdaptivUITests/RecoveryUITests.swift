import XCTest

/// Recovery: opened from Home, its sections, the ranges, a failed training load and large text.
final class RecoveryUITests: UITestCase {
    private var range: XCUIElement { app.segmentedControls.firstMatch }

    private func openRecovery() {
        signInToHome()
        let hero = app.buttons[AccessibilityID.recoveryHero]
        require(hero, "recovery on Home")
        hero.tap()
        require(range, "range control")
    }

    func testPageAndRanges() throws {
        try launch(.normal)
        openRecovery()
        require(element(containing: "Night of Tue 22 → Wed 23 Dec"), "night")
        require(element(containing: "Garmin sleep score 76"), "sleep score")
        require(element(containing: "Garmin sleep stages: Deep 1:04"), "stages")
        require(element(containing: "Overnight HRV per day"), "HRV chart")
        snap("160-recovery-top")

        scrollTo(element(containing: "Garmin HRV overnight avg:"))
        snap("161-recovery-today")

        let load = element(containing: "Training load, daily:")
        scrollTo(load)
        load.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        require(
            app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", ".+ · [0-9]+ activit(y|ies) · .+"))
                .firstMatch,
            "the load of a day")
        snap("162-recovery-load")
        scrollTo(element(containing: "Sleep duration, daily:"))
        snap("163-recovery-trends")

        // Back to the top, then a week.
        scrollTo(range)
        range.buttons.element(boundBy: 0).tap()
        require(element(containing: "Thu, Dec 17 to Wed, Dec 23"), "the week")
        snap("164-recovery-week")
    }

    func testTrainingLoadFailureAndScreenError() throws {
        try skipInDarkMode()
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/recovery", status: 500, times: 1),
                UITestRoute("GET /v1/views/recovery/garmin", status: 500),
            ])
        openRecovery()
        require(app.staticTexts["Something went wrong"], "error title")
        retryButton.tap()
        require(element(containing: "Garmin sleep score 76"), "the metrics after retry")
        let failed = element(containing: "Training load could not be loaded.")
        scrollTo(failed)
        require(element(containing: "Sleep duration, daily:"), "the other trends")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openRecovery()
        require(element(containing: "Garmin sleep score 76"), "sleep score")
        snap("165-recovery-large-text-top")
        scrollTo(element(containing: "Resting HR:"))
        snap("166-recovery-large-text-tiles")
    }
}
