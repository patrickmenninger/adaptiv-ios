import XCTest

// One class per area: each screen opens and shows its content. Which class runs on a push is decided in
// scripts/ui-tests-for.mjs; a class that is not named there runs only in the full run.

final class HomeUITests: UITestCase {
    func testRecoveryAndGoal() throws {
        try launch()
        let title = app.staticTexts["Today"]
        require(title, "Home")
        pull(from: title, to: 0.85)
        require(app.staticTexts["Body Battery"], "the graphs")
        snap("11-recovery")
        pull(from: title, to: 0.2)
        tap(app.buttons[AccessibilityID.homeGoal], "the goal")
        require(app.buttons["goal.close"], "the goal's page")
        snap("12-goal")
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
        app.buttons["tab.month"].tap()
        require(app.staticTexts["Consistency"], "the month")
        snap("15-calendar-month")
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
    }

    func testFinishedCardio() throws {
        let id = try recordedId("session-cardio", "session")
        try show("session/\(id)", "Notes", as: "23-finished-cardio")
    }
}

final class LibraryUITests: UITestCase {
    func testExercises() throws {
        try show("exercises", "Bench Press", as: "30-exercises")
        app.buttons["tab.workouts"].tap()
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
        tap(app.buttons[AccessibilityID.pickerAdd], "Add 2")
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
}

final class CoachUITests: UITestCase {
    func testCoach() throws {
        try show("coach", "review", as: "60-coach")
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
    func testSettings() throws {
        try show("settings", "Training thresholds", as: "80-settings")
    }

    func testUsage() throws {
        try show("usage", "Never used", as: "81-usage")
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
