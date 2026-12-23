import XCTest

/// The page of a finished workout.
final class FinishedWorkoutUITests: UITestCase {
    private let strength = "8719c337-9387-4e26-a7c5-236147028009"
    private let cardio = "685ca086-6617-4688-94cb-bd65abfbd7bf"
    private let watchRun = "5eed0000-0000-4000-8000-000000000042"
    private let squat = "c231f974-e759-4985-8da3-9353832720ec"
    private let press = "32200033-f318-45d9-8d66-c6f012cb57ba"

    private func tabButton(_ name: String) -> XCUIElement { app.buttons[AccessibilityID.finishedTab(name)] }
    private func closed(_ id: String) -> XCUIElement { app.buttons[AccessibilityID.finishedExercise(id)] }
    private func openName(_ id: String) -> XCUIElement { app.buttons[AccessibilityID.finishedExerciseName(id)] }

    private func openHistory() {
        openTab("More")
        let history = app.buttons[AccessibilityID.moreRow("history")]
        scrollTo(history)
        history.tap()
    }

    private func open(_ id: String) {
        let row = app.buttons[AccessibilityID.historyRow(id)]
        scrollTo(row)
        row.tap()
        require(tabButton("workout"), "finished workout")
    }

    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    private func choose(_ name: String) {
        let button = tabButton(name)
        scrollTo(button)
        button.tap()
        XCTAssertTrue(button.isSelected)
    }

    private func show(_ text: String) {
        scrollTo(element(containing: text))
    }

    /// The recorded cardio session with a recovery that was made longer.
    private func changedCardio() throws -> String {
        try changedAnswer("session-cardio") {
            $0["deviations"] = [
                [
                    "id": "00000000-0000-4000-8000-00000000d002", "kind": "other",
                    "details": [
                        "change": "edited_step", "step": ["step_type": "recovery", "duration_s": 90],
                        "fields": ["duration_s": ["from": 90, "to": 120]],
                    ],
                ]
            ]
        }
    }

    /// The recorded strength session with a superset, a replaced and an extra exercise and changes.
    private func changedStrength() throws -> String {
        try changedAnswer("session-strength") {
            var blocks = $0["blocks"] as? [[String: Any]] ?? []
            for index in blocks.indices where index < 2 {
                blocks[index]["superset_id"] = "00000000-0000-4000-8000-00000000aaaa"
            }
            $0["blocks"] = blocks
            var comparison = $0["comparison"] as? [String: Any] ?? [:]
            var cards = comparison["cards"] as? [[String: Any]] ?? []
            if cards.count == 4 {
                cards[2]["removed"] = true
                cards[2]["removed_reason"] = "Knee sore"
                cards[2]["replaced_by"] = cards[3]["exercise_id"]
                cards[3]["planned"] = false
                cards[3]["replaces"] = cards[2]["exercise_id"]
            }
            comparison["cards"] = cards
            $0["comparison"] = comparison
            $0["deviations"] = [
                [
                    "id": "00000000-0000-4000-8000-00000000d001", "kind": "fewer_reps",
                    "planned_set_id": "32564e69-0dfe-468b-8c32-3d6c838a48b3", "reason": "Grip gave out",
                ]
            ]
        }
    }

    func testStrength() throws {
        try launch(
            .normal,
            routes: [UITestRoute("GET /v1/views/sessions/\(strength)", body: try changedStrength())])
        signIn()
        openHistory()
        open(strength)
        require(element(containing: "Thu 17 Dec · 6:36 AM"), "date")
        require(element(containing: "Active time: 1:06:31"), "active time")
        require(element(containing: "from your logged sets"), "records")
        XCTAssertTrue(tabButton("workout").isSelected)
        snap("31-finished-strength")

        // The superset is the first unit, so both of its exercises are open.
        require(openName(squat), "open exercise")
        XCTAssertFalse(closed(squat).exists)
        require(closed(press), "closed exercise")
        XCTAssertTrue(closed(press).label.contains("Replaced with Seated Calf Raise"), closed(press).label)
        scrollTo(closed(press))
        closed(press).tap()
        require(openName(press), "opened exercise")
        require(closed(squat), "the superset closed")
        scrollTo(openName(press))
        snap("32-finished-exercise-open")

        show("Fewer reps · Romanian Deadlift · set 2")
        require(element(containing: "Plan as of revision 1"), "plan")
        snap("33-finished-changes")

        choose("insights")
        require(element(containing: "Calculated from logged sets: reps × weight."), "volume")
        require(element(containing: "Total: 13 sets, 125 reps, volume 11,995 kg"), "totals")
        snap("34-finished-insights")
        require(element(containing: "Muscles worked"), "muscles")
        show("3 primary · 10 secondary · 8")
        snap("102-finished-muscles")

        choose("garmin")
        require(element(containing: "No Garmin activity linked"), "no activity")
        choose("notes")
        require(element(containing: "Session RPE: 9"), "notes")

        choose("workout")
        scrollTo(closed(squat))
        closed(squat).tap()
        scrollTo(openName(squat))
        openName(squat).tap()
        require(element(containing: "From exercise database"), "exercise page")
    }

    func testCardioAndGarmin() throws {
        try launch(
            .normal,
            routes: [UITestRoute("GET /v1/views/sessions/\(cardio)", body: try changedCardio())])
        signIn()
        openHistory()
        open(cardio)
        require(element(containing: "Wed 16 Dec · 6:00 PM"), "date")
        require(element(containing: "Time: 46:50, plan 1:00:00"), "plan against actual")
        require(element(containing: "Actual values are from the linked Garmin activity."), "source")
        let chart = element(containing: "Line: Garmin pace, higher is faster.")
        scrollTo(chart)
        snap("100-finished-cardio-top")
        require(element(containing: "target 3:00–3:10 /km · Garmin laps"), "reps")
        let miss = element(containing: "Rep 5, pace 3:12, heart rate 176, outside the target pace")
        scrollTo(miss)
        snap("35-finished-reps")
        show("Easy, build gradually")
        snap("101-finished-steps")
        show("Pace (calculated): 4:31 /km")
        require(element(containing: "Entered manually"), "results")
        snap("36-finished-results")
        show("Recovery: 1:30 → 2:00")
        choose("insights")
        require(element(containing: "Calc. pace: 4:31 /km"), "actual values")
        goBack()

        open(watchRun)
        choose("garmin")
        require(element(containing: "Running · 5.6 km · 33:00 · avg 148 bpm"), "summary")
        require(app.buttons[AccessibilityID.finishedActivity], "link to the activity")
        require(element(containing: "No GPS track for this activity"), "the Garmin sections")
        snap("37-finished-garmin")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        signIn()
        openHistory()
        open(strength)
        require(openName(squat), "open exercise")
        scrollTo(openName(squat))
        snap("38-finished-strength-large-text")
        goBack()

        open(cardio)
        scrollTo(element(containing: "Rep 1, pace 3:03"))
        snap("39-finished-reps-large-text")
    }
}
