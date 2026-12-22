import XCTest

/// Signing in and out, and the screens shown instead of the app.
final class SignInUITests: UITestCase {
    func testSignInTabsAndMoreScreens() throws {
        try inBothAppearances {
            try launch(.normal)
            require(emailField, "sign-in screen")
            XCTAssertFalse(app.staticTexts[Self.sessionEndedText].exists)
            snap("01-sign-in")

            signIn()
            require(app.navigationBars["Home"], "Home title")
            snap("02-home")
            for (name, shot) in [("Calendar", "03-calendar"), ("Goals", "04-goals")] {
                openTab(name)
                require(app.navigationBars[name], "\(name) title")
                snap(shot)
            }

            openTab("More")
            require(app.navigationBars["More"], "More title")
            require(element(containing: "Alex"), "profile name")
            require(element(containing: Self.email), "profile email")
            require(element(containing: "kg · km · America/New_York"), "units and timezone")
            snap("05-more-top")

            let rows = [
                ("history", "History"),
                ("records", "Records"),
                ("coach", "Coach"),
                ("coachMemory", "What your coach knows"),
                ("workouts", "Workouts"),
                ("exercises", "Exercises"),
                ("integrations", "Integrations"),
                ("export", "Export data"),
                ("settings", "Settings"),
            ]
            for (index, (id, title)) in rows.enumerated() {
                let row = app.buttons[AccessibilityID.moreRow(id)]
                scrollTo(row)
                row.tap()
                let bar = app.navigationBars[title]
                require(bar, "\(title) screen")
                snap(String(format: "%02d-more-%@", index + 7, id))
                bar.buttons.firstMatch.tap()
                require(app.navigationBars["More"], "More after \(title)")
            }

            scrollTo(signOutButton)
            drag(up: true)
            snap("06-more-bottom")
        }
    }

    func testWrongPasswordKeepsTheEmail() throws {
        try inBothAppearances {
            try launch(.wrongPassword)
            submitSignIn()
            require(signInError, "sign-in error")
            XCTAssertEqual(signInError.label, "Invalid email or password")
            XCTAssertEqual(emailField.value as? String, Self.email)
            XCTAssertEqual(passwordField.value as? String ?? "", "")
            snap("16-sign-in-wrong-password")
        }
    }

    func testSignInServerErrorAndOffline() throws {
        try inBothAppearances {
            try launch(.authUnavailable)
            submitSignIn()
            require(signInError, "sign-in error")
            XCTAssertEqual(signInError.label, "Sign-in is temporarily unavailable. Try again shortly.")
            snap("17-sign-in-unavailable")

            try launch(.offline)
            submitSignIn()
            require(signInError, "sign-in error")
            XCTAssertTrue(signInError.label.contains("the server could not be reached"), signInError.label)
            snap("18-sign-in-offline")
        }
    }

    func testStaysSignedInUntilSignOut() throws {
        try inBothAppearances {
            try launch(.normal)
            signIn()

            // The session comes back from the simulator's Keychain.
            try launch(.normal, reset: false)
            require(app.tabBars.buttons["Home"], "tab bar after relaunch")
            XCTAssertFalse(emailField.exists)

            openTab("More")
            scrollTo(signOutButton)
            signOutButton.tap()
            require(emailField, "sign-in screen after sign-out")
            XCTAssertFalse(app.staticTexts[Self.sessionEndedText].exists)
            snap("19-signed-out")

            try launch(.normal, reset: false)
            require(emailField, "sign-in screen after relaunch")
            XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        }
    }

    func testRefusedRefreshEndsTheSession() throws {
        try inBothAppearances {
            try launch(.refusedRefresh)
            signIn()
            // The first API call, on More, needs a new token.
            openTab("More")
            require(app.staticTexts[Self.sessionEndedText], "session-ended notice")
            require(emailField, "sign-in screen")
            snap("20-session-ended")
        }
    }

    func testStorageAndConfigurationErrors() throws {
        try inBothAppearances {
            try launch(.storageError)
            require(app.staticTexts["Sign-in storage unavailable"], "storage error")
            require(retryButton, "Try again")
            snap("26-storage-error")
            retryButton.tap()
            require(app.staticTexts["Sign-in storage unavailable"], "storage error after retry")

            try launch(.configurationError)
            require(app.staticTexts["This build is not set up correctly"], "configuration error")
            require(element(containing: "AdaptivAPIURL"), "name of the bad value")
            XCTAssertFalse(retryButton.exists)
            snap("27-configuration-error")
        }
    }
}
