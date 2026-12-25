import XCTest

// One class per area: each screen opens and shows its content. Which class runs on a push is decided in
// scripts/ui-tests-for.mjs; a class that is not named there runs only in the full run.

final class HomeUITests: UITestCase {
    func testRecoveryAndGoal() throws {
        try launch()
        let title = app.staticTexts["Today"]
        require(title, "Home")
        snap("10-home")
        // From a workout: the card moves, and the workout does not open.
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home.today.'")).firstMatch
        require(row, "a workout of today")
        pull(from: row, to: 0.85)
        require(app.staticTexts["Body Battery"], "the graphs")
        XCTAssertTrue(title.isHittable, "The drag opened the workout")
        snap("11-recovery")
        read("Sleep for", to: 0.32, "Sat 19 Dec")
        read("HRV for", to: 0.32, "ms")
        snap("16-recovery-held")
        pull(from: title, to: 0.2)
        tap(app.buttons[AccessibilityID.homeGoal], "the goal")
        require(app.buttons["goal.close"], "the goal's page")
        snap("12-goal")
        read("Planned and done time", to: 0.3, "Week of")
        snap("17-goal-held")
    }

    private func pull(from element: XCUIElement, to height: CGFloat) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)),
            withVelocity: .default, thenHoldForDuration: 0.1)
    }

    func testNotices() throws {
        try launch()
        tap(app.buttons[AccessibilityID.homeNotices], "the bell")
        require(app.buttons["popup.close"], "the notices")
        snap("13-notices")
    }
}

final class CalendarUITests: UITestCase {
    func testWeek() throws {
        try show("calendar", "Tuesday", as: "14-calendar-week")
        app.buttons["view.month"].tap()
        require(app.staticTexts["Consistency"], "the month")
        snap("15-calendar-month")
        read("Training on", to: 0.5, "·")
        snap("18-consistency-held")
    }
}

final class WorkoutUITests: UITestCase {
    func testPlannedStrength() throws {
        let id = try recordedId("workout-strength", "workout")
        try show("workout/\(id)", "Start", as: "20-workout-strength")
    }

    func testPlannedCardio() throws {
        let id = try recordedId("workout-cardio", "workout")
        try show("workout/\(id)", "Start", as: "21-workout-cardio")
    }

    func testFinishedStrength() throws {
        let id = try recordedId("session-strength", "session")
        try show("session/\(id)", "Notes", as: "22-finished-strength")
        app.buttons["view.insights"].tap()
        snap("24-insights-strength")
        app.buttons["view.notes"].tap()
        snap("25-notes")
    }

    func testFinishedCardio() throws {
        let id = try recordedId("session-cardio", "session")
        try show("session/\(id)", "Notes", as: "23-finished-cardio")
        read("Workout structure", to: 0.4, " of 6, 800 m")
        snap("28-finished-cardio-held")
        app.buttons["view.insights"].tap()
        snap("26-insights-cardio")
        app.buttons["view.garmin"].tap()
        snap("27-garmin-cardio")
    }
}

final class LibraryUITests: UITestCase {
    func testExercises() throws {
        try show("exercises", "Bench Press", as: "30-exercises")
        type("dumbbell press", into: app.textFields[AccessibilityID.librarySearch], "the search")
        require(element(containing: "Dumbbell Shoulder Press"), "the dumbbell exercise")
        app.buttons["Clear search"].tap()
        app.buttons["view.workouts"].tap()
        require(element(containing: "Parity Tempo Run"), "the workouts")
        snap("32-workouts")
        tap(app.buttons[AccessibilityID.libraryAdd], "the plus")
        tap(app.buttons[AccessibilityID.newWorkoutType("run")], "Run")
        tap(app.buttons[AccessibilityID.builderAddStep], "Add a step")
        require(app.buttons[AccessibilityID.builderStep("add", "repeat")], "the kinds of step")
        snap("33-add-step")
        tap(app.buttons[AccessibilityID.builderStep("add", "repeat")], "Repeat")
        require(app.staticTexts[AccessibilityID.builderStep("1", "count")], "the repeat")
        snap("34-builder-cardio")
        read("Shape of the workout", to: 0.4, " of 3")
        snap("37-builder-cardio-held")
    }

    func testExercise() throws {
        let id = try recordedId("exercise", "exercise")
        try show("exercise/\(id)", "last 11 times", as: "36-exercise")
        read("Volume, last 11 times", to: 0.3, " Dec")
        snap("38-exercise-held")
        drag(up: true)
        tap(app.buttons["exercise.showAll"], "Show all")
        snap("381-exercise-history")
    }

    /// The shared parts of the design, beside each other.
    func testDesignParts() throws {
        try launch(design: true)
        require(element(containing: "Start workout"), "the parts")
        snap("05-design")
        tap(app.buttons["Popup"], "Popup")
        require(app.buttons["popup.close"], "the popup")
        snap("06-popup")
    }

    func testBuilder() throws {
        try launch("new-template/strength")
        tap(app.buttons[AccessibilityID.builderAddExercise], "Add exercises")
        tap(app.buttons[AccessibilityID.pickerRow("Bench Press")], "Bench Press")
        tap(app.buttons[AccessibilityID.pickerRow("Pull-ups")], "Pull-ups")
        snap("35-add-exercises")
        // One that is not there yet.
        type("dumbbell fly", into: app.textFields[AccessibilityID.pickerSearch], "the search")
        tap(app.buttons[AccessibilityID.pickerNew], "New exercise")
        tap(app.buttons["exercise.form.main muscles.chest"], "Chest")
        snap("39-new-exercise")
        tap(app.buttons[AccessibilityID.exerciseFormSave], "Add exercise")
        requireWrite("/v1/exercises/create")
        require(app.buttons[AccessibilityID.pickerRow("Fly")], "the new exercise")
        tap(app.buttons[AccessibilityID.pickerAdd], "Add 3")
        require(element(containing: "Add a set"), "the exercises")
        snap("31-builder-strength")
    }
}

final class RecoveryUITests: UITestCase {
    func testRecovery() throws {
        try show("recovery", "HRV", as: "40-recovery")
    }
}

final class GoalsUITests: UITestCase {
    func testGoal() throws {
        let id = try recordedId("goal-with-plan", "goal")
        try show("goal/\(id)", "Milestones", as: "50-goal")
    }

    func testGoalForm() throws {
        try show("new-goal", "Priority", as: "51-goal-form")
    }

    func testPlanReview() throws {
        let id = try recordedId("goal-with-review", "goal")
        try launch("goal/\(id)")
        tap(app.buttons[AccessibilityID.planReview], "Review plan")
        require(app.buttons[AccessibilityID.planReviewAccept], "Accept plan")
        snap("52-plan-review")
    }
}

final class CoachUITests: UITestCase {
    func testCoach() throws {
        try show("coach", "review", as: "60-coach")
    }

    func testProposal() throws {
        let id = try recordedId("proposal-revise", "proposal")
        try show("proposal/\(id)", "Approve", as: "61-proposal")
    }
}

final class HistoryUITests: UITestCase {
    func testHistory() throws {
        try show("history", "Garmin", as: "70-history")
    }

    func testActivity() throws {
        let id = try recordedId("activity-gps", "activity")
        try show("activity/\(id)", "Distance", as: "71-activity")
    }
}

final class SettingsUITests: UITestCase {
    func testMenu() throws {
        try show("settings", "Training numbers", as: "80-settings")
    }

    func testYouRecordsAndWeight() throws {
        try show("settings-you", "Week starts on", as: "81-settings-you")
        tap(app.buttons[AccessibilityID.moreRow("records")], "Records row")
        require(element(containing: "One rep"), "Records")
        snap("89-records")
        tap(app.buttons["filter.run"], "Run")
        require(element(containing: "Half marathon"), "Run records")
        snap("891-records-run")
        tap(app.buttons["page.back"], "Back")
        tap(app.buttons[AccessibilityID.settingsWeight], "Weight row")
        require(element(containing: "Recent weigh-ins"), "Weight")
        snap("892-weight")
    }

    func testUnitsAreSavedOneByOne() throws {
        try show("settings-units", "Distance", as: "82-settings-units")
        tap(app.buttons["\(AccessibilityID.settingsWeightUnit).lb"], "Pounds")
        requireWrite("/v1/settings/update")
    }

    func testTrainingNumbers() throws {
        try show("settings-numbers", "Run threshold", as: "83-settings-numbers")
        tap(app.buttons[AccessibilityID.settingsFtp], "Bike FTP")
        require(app.buttons[AccessibilityID.settingsSave], "Save")
        snap("831-settings-number-popup")
    }

    func testCoach() throws {
        try show("settings-coach", "Weekly review", as: "84-settings-coach")
        tap(app.buttons[AccessibilityID.coachAccess], "Coach access")
        require(element(containing: "Coach tokens"), "Coach access")
        snap("841-settings-coach-access")
    }

    func testNotifications() throws {
        try show("settings-notifications", "Rest timer", as: "85-settings-notifications")
    }

    func testConnections() throws {
        try launch("settings")
        tap(app.buttons[AccessibilityID.moreRow("integrations")], "Connections row")
        require(element(containing: "MyNetDiary"), "Connections")
        snap("86-connections")
        tap(app.buttons[AccessibilityID.moreRow("garmin")], "Garmin row")
        require(element(containing: "Recent syncs"), "Garmin")
        snap("861-garmin")
    }

    func testAppearance() throws {
        try show("settings-appearance", "Match iPhone", as: "87-appearance")
    }

    func testExport() throws {
        try launch("settings")
        tap(app.buttons[AccessibilityID.moreRow("export")], "Export row")
        require(element(containing: "Planned workouts"), "Export data")
        snap("88-export")
    }

    func testUsageAndWidgets() throws {
        try show("usage", "Never used", as: "893-usage")
        try show("widgets", "Add it to your Home Screen", as: "894-widgets")
    }
}

/// The Lock Screen and Dynamic Island views, drawn inside the app.
final class LiveActivityUITests: UITestCase {
    func testGallery() throws {
        try launch(gallery: true)
        require(element(containing: "Resting"), "the gallery")
        snap("90-live-activity")
    }
}
