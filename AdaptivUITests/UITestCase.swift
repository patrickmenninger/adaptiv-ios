import UIKit
import XCTest

/// Launching, looking things up and taking screenshots. The app runs in its UI-test mode
/// (Adaptiv/UITestSupport): no network, its own Keychain item and cache.
///
/// Only the essentials are tested here, in light mode: a screen opens and shows its content, and the main
/// flows work. Rules, texts and edge cases belong in the Swift tests of AdaptivKit. A push runs the class
/// of each changed screen (scripts/ui-tests-for.mjs) and `SmokeUITests`.
@MainActor
class UITestCase: XCTestCase {
    static let email = "ui-test@adaptiv.test"
    static let password = "fake-pass"
    static let timeout: TimeInterval = 30

    lazy var app = XCUIApplication()
    /// The writes of the last launch, appended by the app's mock.
    private let writesFile = FileManager.default.temporaryDirectory.appending(path: "uitest-writes.jsonl")

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// What the screen looked like when a test failed.
    override func record(_ issue: XCTIssue) {
        let name = self.name.filter { $0.isLetter || $0.isNumber || $0 == " " }.replacing(" ", with: "-")
        snap("99-failed-\(name)")
        super.record(issue)
    }

    // MARK: - Launch

    /// - Parameters:
    ///   - screen: What to open at once: "calendar", "goals", "more", or a route of `UITestMode.start`,
    ///     such as "session/<id>". Nil opens Home.
    ///   - signedIn: False starts at the sign-in screen.
    ///   - routes: Changes to what the mock answers.
    ///   - gallery: Show the Live Activity's views instead of the app.
    ///   - design: Show the design's shared parts instead of the app.
    func launch(
        _ screen: String? = nil, signedIn: Bool = true, routes: [UITestRoute] = [], gallery: Bool = false,
        design: Bool = false
    ) throws {
        app.terminate()
        // The recorded answers are resources of this bundle; the app reads them from the Mac's disk.
        let fixtures = try XCTUnwrap(Bundle(for: UITestCase.self).resourceURL, "no resources in the test bundle")
        if FileManager.default.fileExists(atPath: writesFile.path) {
            try FileManager.default.removeItem(at: writesFile)
        }
        var environment = [
            "ADAPTIV_UITEST_SCENARIO": "normal",
            "ADAPTIV_UITEST_FIXTURES": fixtures.path,
            "ADAPTIV_UITEST_WRITES": writesFile.path,
            "ADAPTIV_UITEST_ROUTES": String(decoding: try JSONEncoder().encode(routes), as: UTF8.self),
            "ADAPTIV_UITEST_RESET": "1",
        ]
        if signedIn { environment["ADAPTIV_UITEST_SIGNED_IN"] = "1" }
        if let screen { environment["ADAPTIV_UITEST_START"] = screen }
        if gallery { environment["ADAPTIV_UITEST_GALLERY"] = "1" }
        if design { environment["ADAPTIV_UITEST_DESIGN"] = "1" }
        app.launchEnvironment = environment
        app.launch()
    }

    /// What the app has written since the last launch, oldest first.
    func recordedWrites() throws -> [UITestWrite] {
        guard FileManager.default.fileExists(atPath: writesFile.path) else { return [] }
        return try String(contentsOf: writesFile, encoding: .utf8)
            .split(separator: "\n")
            .map { try JSONDecoder().decode(UITestWrite.self, from: Data($0.utf8)) }
    }

    func requireWrite(_ path: String, file: StaticString = #filePath, line: UInt = #line) {
        let written = XCTNSPredicateExpectation(
            predicate: NSPredicate { [self] _, _ in
                MainActor.assumeIsolated { (try? recordedWrites().contains { $0.path == path }) ?? false }
            }, object: nil)
        XCTAssertEqual(
            XCTWaiter().wait(for: [written], timeout: Self.timeout), .completed, "Not written: \(path)",
            file: file, line: line)
    }

    // MARK: - Recorded answers

    private func recorded(_ fixture: String) throws -> [String: Any] {
        let directory = try XCTUnwrap(Bundle(for: UITestCase.self).resourceURL, "no resources in the test bundle")
        let data = try Data(contentsOf: directory.appending(path: "\(fixture).json"))
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// The id of what a recorded answer is about, for example `recordedId("workout-strength", "workout")`.
    func recordedId(_ fixture: String, _ key: String) throws -> String {
        try XCTUnwrap((try recorded(fixture)[key] as? [String: Any])?["id"] as? String, "no id in \(fixture)")
    }

    /// A recorded answer with some values changed, for a route body.
    func changedAnswer(_ fixture: String, _ change: (inout [String: Any]) -> Void) throws -> String {
        var object = try recorded(fixture)
        change(&object)
        return String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    // MARK: - Elements

    func anything(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Any element whose label contains `text`; combined elements hold several lines in one label.
    func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func require(
        _ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForExistence(timeout: Self.timeout), "Missing: \(what)", file: file, line: line)
    }

    /// Opens a screen, waits for a text of its content and takes its picture.
    func show(
        _ screen: String?, _ text: String, as picture: String, routes: [UITestRoute] = [],
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        try launch(screen, routes: routes)
        require(element(containing: text), "\(text) on \(screen ?? "home")", file: file, line: line)
        snap(picture)
    }

    // MARK: - Actions

    /// Taps once the element takes taps, scrolling to it if needed.
    func tap(_ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        require(element, what, file: file, line: line)
        for _ in 0..<12 where !element.isHittable {
            drag(up: element.frame.midY > app.windows.firstMatch.frame.midY)
        }
        element.tap()
    }

    /// Text can only be typed once the field has the keyboard.
    func type(_ text: String, into field: XCUIElement, _ what: String) {
        tap(field, what)
        let focused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        if XCTWaiter().wait(for: [focused], timeout: 5) != .completed { field.tap() }
        field.typeText(text)
    }

    /// Moves the content up (to see what is below) or down, without a fling.
    func drag(up: Bool) {
        let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let (start, end) = up ? (low, high) : (high, low)
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.1)
    }

    /// Holds the graph whose spoken text begins with `label` and drags across it. In a UI test what the finger
    /// was on stays after it is gone.
    func read(
        _ label: String, to end: CGFloat, _ text: String, file: StaticString = #filePath, line: UInt = #line
    ) {
        let graph = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
        require(graph, label, file: file, line: line)
        for _ in 0..<6 where !app.windows.firstMatch.frame.insetBy(dx: 0, dy: 110).contains(graph.frame) {
            drag(up: graph.frame.midY > app.windows.firstMatch.frame.midY)
        }
        graph.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).press(
            forDuration: 0.4, thenDragTo: graph.coordinate(withNormalizedOffset: CGVector(dx: end, dy: 0.6)),
            withVelocity: .default, thenHoldForDuration: 0.2)
        require(element(containing: text), "what is under the finger", file: file, line: line)
    }

    // MARK: - Screenshots

    /// Attaches the screen as `<name>`, once it has stopped changing. Names start with a number.
    func snap(_ name: String) {
        var shot = XCUIScreen.main.screenshot()
        for _ in 0..<8 {
            let next = XCUIScreen.main.screenshot()
            let isSettled = next.pngRepresentation == shot.pngRepresentation
            shot = next
            if isSettled { break }
        }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
