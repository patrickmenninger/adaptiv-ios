import XCTest

/// Runs on every push: the app starts, signs in and shows its tabs.
final class SmokeUITests: UITestCase {
    func testSignIn() throws {
        try launch(signedIn: false)
        snap("01-sign-in")
        type(Self.email + "\n", into: app.textFields[AccessibilityID.signInEmail], "email field")
        type(Self.password + "\n", into: app.secureTextFields[AccessibilityID.signInPassword], "password field")
        require(app.staticTexts["This week"], "Home after the sign-in")
    }

    func testTabs() throws {
        try launch()
        require(app.staticTexts["This week"], "Home")
        snap("02-home")
        tap(app.buttons[AccessibilityID.tabCalendar], "Calendar tab")
        require(element(containing: "Week"), "Calendar")
        tap(app.buttons[AccessibilityID.tabWorkouts], "Workouts tab")
        require(element(containing: "Workouts"), "Workouts")
        tap(app.buttons[AccessibilityID.tabSettings], "Settings tab")
        require(element(containing: "Training numbers"), "Settings")
        snap("03-settings")
        tap(app.buttons[AccessibilityID.tabHome], "Home tab")
        require(app.staticTexts["This week"], "Home again")
    }
}
