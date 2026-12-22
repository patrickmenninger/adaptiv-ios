import XCTest

/// Launching, looking things up and taking screenshots. The app runs in its UI-test mode
/// (Adaptiv/UITestSupport): no network, its own Keychain item and cache.
@MainActor
class UITestCase: XCTestCase {
    /// What the app is told to fake. The raw values are those of `UITestMode.Scenario`.
    enum Scenario: String {
        case normal, wrongPassword, authUnavailable, offline
        case settingsFailsOnce, slowSettings, refusedRefresh
        case storageError, configurationError
    }

    static let email = "ui-test@adaptiv.test"
    static let password = "fake-pass"
    static let sessionEndedText = "You were signed out. Sign in again."
    static let timeout: TimeInterval = 30

    lazy var app = XCUIApplication()
    private(set) var appearanceName = "light"

    // MARK: - Launch

    /// Runs `body` in light and then in dark mode.
    func inBothAppearances(_ body: () throws -> Void) rethrows {
        continueAfterFailure = false
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = .light }
        for (name, appearance) in [("light", XCUIDevice.Appearance.light), ("dark", .dark)] {
            appearanceName = name
            XCUIDevice.shared.appearance = appearance
            try body()
            app.terminate()
        }
    }

    /// - Parameters:
    ///   - reset: Forget the stored session and the cache first. Without it they are as the last launch left them.
    ///   - staleCache: Treat cached views as old, so that they are shown and fetched again.
    ///   - largeText: Use an accessibility text size.
    func launch(
        _ scenario: Scenario, reset: Bool = true, staleCache: Bool = false, largeText: Bool = false
    ) throws {
        app.terminate()
        let fixture = try XCTUnwrap(
            Bundle(for: UITestCase.self).url(forResource: "settings", withExtension: "json"),
            "settings.json is not in the test bundle")
        var environment = [
            "ADAPTIV_UITEST_SCENARIO": scenario.rawValue,
            "ADAPTIV_UITEST_SETTINGS": try String(contentsOf: fixture, encoding: .utf8),
        ]
        if reset { environment["ADAPTIV_UITEST_RESET"] = "1" }
        if staleCache { environment["ADAPTIV_UITEST_STALE_CACHE"] = "1" }
        app.launchEnvironment = environment
        app.launchArguments =
            largeText
            ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] : []
        app.launch()
    }

    // MARK: - Elements

    var emailField: XCUIElement { app.textFields[AccessibilityID.signInEmail] }
    var passwordField: XCUIElement { app.secureTextFields[AccessibilityID.signInPassword] }
    var signInError: XCUIElement { app.staticTexts[AccessibilityID.signInError] }
    var signOutButton: XCUIElement { app.buttons[AccessibilityID.signOut] }
    var retryButton: XCUIElement { app.buttons[AccessibilityID.errorRetry] }

    /// Any element whose label contains `text`; combined elements hold several lines in one label.
    func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", text))
            .firstMatch
    }

    func require(
        _ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForExistence(timeout: Self.timeout), "Missing: \(what)", file: file, line: line)
    }

    func requireGone(
        _ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForNonExistence(timeout: Self.timeout), "Still there: \(what)", file: file, line: line)
    }

    // MARK: - Actions

    /// Fills the form and submits it with the keyboard.
    func submitSignIn() {
        require(emailField, "email field")
        focus(emailField)
        emailField.typeText(Self.email + "\n")
        focus(passwordField)
        passwordField.typeText(Self.password + "\n")
    }

    /// Text can only be typed once the field has the keyboard.
    private func focus(_ field: XCUIElement) {
        let focused = NSPredicate(format: "hasKeyboardFocus == true")
        for _ in 0..<3 {
            let expectation = XCTNSPredicateExpectation(predicate: focused, object: field)
            if XCTWaiter().wait(for: [expectation], timeout: 3) == .completed { return }
            field.tap()
        }
        let expectation = XCTNSPredicateExpectation(predicate: focused, object: field)
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: Self.timeout), .completed, "Field has no keyboard focus")
    }

    func signIn() {
        submitSignIn()
        require(app.tabBars.buttons["Home"], "tab bar after sign-in")
    }

    func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        require(tab, "\(name) tab")
        tab.tap()
    }

    /// Scrolls until the element is clear of the navigation bar and the tab bar.
    func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        require(element, "element to scroll to", file: file, line: line)
        for _ in 0..<15 {
            let top = app.navigationBars.firstMatch.frame.maxY
            let bottom = app.tabBars.firstMatch.frame.minY
            let frame = element.frame
            if frame.minY >= top && frame.maxY <= bottom { return }
            drag(up: frame.maxY > bottom)
        }
        XCTFail("Could not scroll to the element", file: file, line: line)
    }

    /// Moves the content up (to see what is below) or down, without a fling.
    func drag(up: Bool) {
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let (start, end) = up ? (low, high) : (high, low)
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    // MARK: - Screenshots

    /// Attaches the screen as `<name>-<light|dark>`, once it has stopped changing.
    func snap(_ name: String) {
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 10)
        var shot = XCUIScreen.main.screenshot()
        for _ in 0..<15 {
            let next = XCUIScreen.main.screenshot()
            let isSettled = next.pngRepresentation == shot.pngRepresentation
            shot = next
            if isSettled { break }
        }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(name)-\(appearanceName)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
