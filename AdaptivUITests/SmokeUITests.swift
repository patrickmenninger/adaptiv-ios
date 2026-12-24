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
        for tab in ["Calendar", "Goals", "More"] {
            app.tabBars.buttons[tab].tap()
            require(app.navigationBars[tab], tab)
        }
    }
}
