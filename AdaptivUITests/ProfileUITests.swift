import XCTest

/// The loading, error and saved-copy states of the profile card, and large text.
final class ProfileUITests: UITestCase {
    private static let unitsLine = "kg · km · America/New_York"

    func testLoading() throws {
        try inBothAppearances {
            try launch(.slowSettings)
            signIn()
            openTab("More")
            require(element(containing: "Loading"), "loading placeholder")
            XCTAssertFalse(element(containing: Self.unitsLine).exists)
            snap("21-more-profile-loading")
        }
    }

    func testErrorWithoutSavedCopyThenRetry() throws {
        try inBothAppearances {
            try launch(.settingsFailsOnce)
            signIn()
            openTab("More")
            require(app.staticTexts["Something went wrong"], "error title")
            require(retryButton, "Try again")
            XCTAssertFalse(element(containing: Self.unitsLine).exists)
            snap("22-more-profile-error")

            retryButton.tap()
            require(element(containing: Self.unitsLine), "profile after retry")
            requireGone(retryButton, "Try again")
            snap("23-more-profile-retried")
        }
    }

    func testServerErrorKeepsTheSavedCopy() throws {
        try inBothAppearances {
            try saveProfile()

            try launch(.settingsFailsOnce, reset: false, staleCache: true)
            openTab("More")
            require(element(containing: "Showing saved details."), "saved-details notice")
            require(element(containing: Self.unitsLine), "saved profile")
            snap("24-more-saved-details-server-error")

            retryButton.tap()
            requireGone(element(containing: "Showing saved details."), "notice after retry")
            require(element(containing: Self.unitsLine), "profile after retry")
        }
    }

    func testOfflineKeepsTheSavedCopy() throws {
        try inBothAppearances {
            try saveProfile()

            try launch(.offline, reset: false, staleCache: true)
            openTab("More")
            require(element(containing: "could not be reached"), "offline notice")
            require(element(containing: Self.unitsLine), "saved profile")
            snap("25-more-saved-details-offline")
        }
    }

    func testLargeText() throws {
        try inBothAppearances {
            try launch(.normal, largeText: true)
            require(emailField, "sign-in screen")
            snap("28-sign-in-large-text")

            signIn()
            openTab("More")
            require(element(containing: Self.unitsLine), "profile")
            snap("29-more-large-text-top")
            scrollTo(signOutButton)
            drag(up: true)
            snap("30-more-large-text-bottom")
        }
    }

    /// Signs in and opens More, which leaves a cached copy of the settings.
    private func saveProfile() throws {
        try launch(.normal)
        signIn()
        openTab("More")
        require(element(containing: Self.unitsLine), "profile")
    }
}
