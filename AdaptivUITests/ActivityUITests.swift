import XCTest

/// One Garmin activity.
final class ActivityUITests: UITestCase {
    private let gps = "04df1380-99be-40f7-a19d-185e1fcc1810"
    private let noGPS = "5eed0000-0000-4000-8000-000000000051"
    private let noHeartRate = "5eed0000-0000-4000-8000-000000000052"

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

    /// The line a chart writes for the moment picked.
    private func reading(_ pattern: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
    }

    func testThreeActivities() throws {
        try launch(.normal)
        signIn()
        openActivities()
        open(gps)
        require(element(containing: "Route map"), "map")
        require(element(containing: "(America/New_York)"), "time and timezone")
        require(element(containing: "Source: Garmin GPS"), "route source")
        require(element(containing: "Duration: 46:50"), "duration")
        require(element(containing: "Distance: 10.35 km"), "distance")
        require(element(containing: "Avg pace (calculated): 4:31 /km"), "calculated pace")
        XCTAssertFalse(element(containing: "Avg power").exists)
        XCTAssertFalse(element(containing: "New record").exists)
        snap("70-activity")

        let heartRate = element(containing: "Heart rate over 47 minutes, from 98 to 178 bpm")
        reveal(heartRate)
        heartRate.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
            .press(
                forDuration: 0.05,
                thenDragTo: heartRate.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)))
        require(reading("[0-9:]+ · [0-9]+ bpm"), "heart rate at a moment")
        snap("71-activity-charts")

        reveal(element(containing: "Lap 3, 248 m, 1:30"))
        snap("72-activity-laps")
        goBack()

        open(noGPS)
        require(element(containing: "No GPS track for this activity"), "no track")
        require(element(containing: "Distance: 3.3 km"), "distance")
        require(element(containing: "No time-series data yet"), "no samples")
        XCTAssertFalse(element(containing: "Avg pace").exists)
        snap("73-activity-no-gps")
        goBack()

        open(noHeartRate)
        require(element(containing: "Duration: 40:00"), "duration")
        XCTAssertFalse(element(containing: "Avg HR").exists)
        XCTAssertFalse(element(containing: "Distance:").exists)
        snap("74-activity-no-heart-rate")
    }

    func testPowerSetsGapRecordsAndErrors() throws {
        let changed = try changedAnswer("activity-gps") {
            var activity = $0["activity"] as? [String: Any] ?? [:]
            activity["avg_power_w"] = 231
            var extras = activity["extra_metrics"] as? [String: Any] ?? [:]
            extras["summarizedExerciseSets"] = [["category": "BENCH_PRESS", "sets": 3, "reps": 24]]
            activity["extra_metrics"] = extras
            $0["activity"] = activity
            var samples = $0["samples"] as? [String: Any] ?? [:]
            var heartRate = samples["hr_bpm"] as? [Any] ?? []
            // A gap across the middle.
            for index in heartRate.indices where (200..<360).contains(index) { heartRate[index] = NSNull() }
            samples["hr_bpm"] = heartRate
            samples["power_w"] = heartRate.indices.map { 200 + $0 % 40 }
            $0["samples"] = samples
            $0["newRecords"] = [["key": "run_5k", "value": 1361, "previous": 1400]]
        }
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/activities/\(gps)", body: changed),
                UITestRoute("GET /v1/views/activities/\(noGPS)", status: 500, times: 1),
                UITestRoute("GET /v1/views/activities/\(noHeartRate)", status: 404),
            ])
        signIn()
        openActivities()
        open(gps)
        require(element(containing: "calculated by adaptiv"), "records source")
        require(element(containing: "was 23:20"), "new record")
        require(element(containing: "Avg power: 231 W"), "power")
        snap("75-activity-records")
        reveal(element(containing: "Bench Press"))
        snap("76-activity-strength-sets")

        let heartRate = element(containing: "Heart rate over 47 minutes")
        reveal(heartRate)
        heartRate.tap()
        require(reading("[0-9:]+ · No data"), "a moment in the gap")
        snap("77-activity-gap")
        reveal(element(containing: "Power over 47 minutes"))
        goBack()

        open(noGPS)
        require(retryButton, "retry")
        retryButton.tap()
        require(element(containing: "No GPS track for this activity"), "the activity after retry")
        goBack()

        open(noHeartRate)
        require(element(containing: "This no longer exists."), "not found")
        XCTAssertFalse(retryButton.exists)
        snap("78-activity-not-found")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        signIn()
        openActivities()
        open(gps)
        require(element(containing: "Duration: 46:50"), "duration")
        snap("79-activity-large-text")
    }
}
