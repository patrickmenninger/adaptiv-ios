import UIKit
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
    /// The writes of the last launch, appended by the app's mock.
    private let writesFile = FileManager.default.temporaryDirectory.appending(path: "uitest-writes.jsonl")
    /// The notifications and activities the last launch would have made.
    private let signalsFile = FileManager.default.temporaryDirectory.appending(path: "uitest-signals.jsonl")

    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    /// "light" or "dark": what the CI job set in the simulator before the tests.
    private let appearanceName = ProcessInfo.processInfo.environment["ADAPTIV_APPEARANCE"] ?? "light"

    override func setUp() async throws {
        continueAfterFailure = false
    }

    // MARK: - Which run

    /// For large text and other looks-only tests: they run in the full run at the end of a milestone,
    /// not on every push.
    func fullRunOnly() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ADAPTIV_FULL"] == "1", "full run only")
    }

    /// For tests without screenshots: dark mode cannot change their result.
    func skipInDarkMode() throws {
        try XCTSkipIf(appearanceName == "dark", "no screenshots")
    }

    // MARK: - Launch

    /// - Parameters:
    ///   - reset: Forget the stored session and the cache first. Without it they are as the last launch left them.
    ///   - staleCache: Treat cached views as old, so that they are shown and fetched again.
    ///   - largeText: Use an accessibility text size.
    ///   - routes: Changes to what the mock answers.
    ///   - alertsOff: As if notifications had been refused.
    ///   - gallery: Show the Live Activity's views instead of the app.
    ///   - activity: Show the running workout's activity above the app, with buttons that work.
    func launch(
        _ scenario: Scenario, reset: Bool = true, staleCache: Bool = false, largeText: Bool = false,
        routes: [UITestRoute] = [], alertsOff: Bool = false, gallery: Bool = false, activity: Bool = false
    ) throws {
        app.terminate()
        // The recorded answers are resources of this bundle; the app reads them from the Mac's disk.
        let fixtures = try XCTUnwrap(Bundle(for: UITestCase.self).resourceURL, "no resources in the test bundle")
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: fixtures.appending(path: "settings.json").path),
            "settings.json is not in the test bundle")
        for file in [writesFile, signalsFile] where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        var environment = [
            "ADAPTIV_UITEST_SCENARIO": scenario.rawValue,
            "ADAPTIV_UITEST_FIXTURES": fixtures.path,
            "ADAPTIV_UITEST_WRITES": writesFile.path,
            "ADAPTIV_UITEST_SIGNALS": signalsFile.path,
            "ADAPTIV_UITEST_ROUTES": String(decoding: try JSONEncoder().encode(routes), as: UTF8.self),
        ]
        if reset { environment["ADAPTIV_UITEST_RESET"] = "1" }
        if staleCache { environment["ADAPTIV_UITEST_STALE_CACHE"] = "1" }
        if alertsOff { environment["ADAPTIV_UITEST_ALERTS_OFF"] = "1" }
        if gallery { environment["ADAPTIV_UITEST_GALLERY"] = "1" }
        if activity { environment["ADAPTIV_UITEST_ACTIVITY"] = "1" }
        app.launchEnvironment = environment
        app.launchArguments =
            largeText
            ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] : []
        app.launch()
    }

    /// What the app has written since the last launch, oldest first.
    func recordedWrites() throws -> [UITestWrite] {
        guard FileManager.default.fileExists(atPath: writesFile.path) else { return [] }
        return try String(contentsOf: writesFile, encoding: .utf8)
            .split(separator: "\n")
            .map { try JSONDecoder().decode(UITestWrite.self, from: Data($0.utf8)) }
    }

    /// The notifications and activities since the last launch, oldest first.
    func recordedSignals() throws -> [UITestSignal] {
        guard FileManager.default.fileExists(atPath: signalsFile.path) else { return [] }
        return try String(contentsOf: signalsFile, encoding: .utf8)
            .split(separator: "\n")
            .map { try JSONDecoder().decode(UITestSignal.self, from: Data($0.utf8)) }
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
    func focus(_ field: XCUIElement) {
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
        // iOS offers to save the password a moment later.
        for _ in 0..<5 where !dismissPasswordSheet() {
            _ = passwordSheetButton(in: app).waitForExistence(timeout: 1)
        }
    }

    private func passwordSheetButton(in host: XCUIApplication) -> XCUIElement { host.buttons["Not Now"] }

    /// Closes the system's "Save Password?" sheet. True if it was there.
    @discardableResult
    private func dismissPasswordSheet() -> Bool {
        for host in [app, springboard] {
            let button = passwordSheetButton(in: host)
            if button.exists {
                button.tap()
                _ = button.waitForNonExistence(timeout: 5)
                return true
            }
        }
        return false
    }

    func openTab(_ name: String) {
        let tab = app.tabBars.buttons[name]
        require(tab, "\(name) tab")
        for _ in 0..<10 where !tab.isHittable {
            if !dismissPasswordSheet() { _ = passwordSheetButton(in: app).waitForExistence(timeout: 1) }
        }
        if !tab.isHittable {
            print(app.debugDescription)
            print(springboard.debugDescription)
            XCTFail("Something covers the \(name) tab")
        }
        tab.tap()
    }

    /// Opens a row of the More tab. A slow simulator can show the row before it takes taps.
    func openFromMore(_ name: String) {
        openTab("More")
        let row = app.buttons[AccessibilityID.moreRow(name)]
        scrollTo(row)
        let canBeTapped = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"), object: row)
        XCTAssertEqual(
            XCTWaiter().wait(for: [canBeTapped], timeout: Self.timeout), .completed, "The \(name) row takes no taps")
        row.tap()
    }

    /// Scrolls until the element is clear of the navigation bar, the tab bar and the rest bar.
    func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        require(element, "element to scroll to", file: file, line: line)
        let restBar = app.descendants(matching: .any).matching(identifier: AccessibilityID.restBar).firstMatch
        var last = ""
        var stuck = 0
        for _ in 0..<30 {
            let top = app.navigationBars.firstMatch.frame.maxY
            var bottom = app.tabBars.firstMatch.frame.minY
            // Less than the 16 points the content ends above the bar, or its last button never counts as clear.
            if restBar.exists { bottom = min(bottom, restBar.frame.minY - 8) }
            let frame = element.frame
            if frame.minY >= top && frame.maxY <= bottom { return }
            // A slow simulator can drop a drag, but not five in a row: the content is at its end.
            let place = "the element is at \(frame.minY)–\(frame.maxY), free are \(top)–\(bottom)"
            stuck = place == last ? stuck + 1 : 0
            last = place
            if stuck == 5 { break }
            drag(up: frame.maxY > bottom)
        }
        XCTFail("Could not scroll to the element: \(last)", file: file, line: line)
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
    func snap(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 10)
        dismissPasswordSheet()
        var shot = settledScreenshot()
        if dismissPasswordSheet() { shot = settledScreenshot() }

        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(name)-\(appearanceName)"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(
            isDark(shot), appearanceName == "dark", "\(name) is not in \(appearanceName) mode",
            file: file, line: line)
    }

    private func settledScreenshot() -> XCUIScreenshot {
        var shot = XCUIScreen.main.screenshot()
        for _ in 0..<15 {
            let next = XCUIScreen.main.screenshot()
            let isSettled = next.pngRepresentation == shot.pngRepresentation
            shot = next
            if isSettled { break }
        }
        return shot
    }

    /// Whether the background is dark, read at the left edge, where no screen has content. Nil if unreadable.
    private func isDark(_ shot: XCUIScreenshot) -> Bool? {
        guard let image = shot.image.cgImage,
            let edge = image.cropping(to: CGRect(x: 2, y: image.height / 2, width: 1, height: 1))
        else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        let isDrawn = pixel.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(edge, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        return isDrawn ? pixel[0] < 128 && pixel[1] < 128 && pixel[2] < 128 : nil
    }
}
