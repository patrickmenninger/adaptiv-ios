import XCTest

extension UITestCase {
    /// The strength workout Home lists for today: the tests' way in to the workout screen.
    static let homeWorkoutId = "40de002f-f8b4-4901-9dbc-ba43e5992124"

    var workoutStart: XCUIElement { app.buttons[AccessibilityID.workoutStart] }
    var workoutStatus: XCUIElement { app.staticTexts[AccessibilityID.workoutStatus] }

    /// Whatever workout is asked for, this answer is given.
    func workoutRoute(body: String, times: Int? = nil) -> UITestRoute {
        UITestRoute("GET /v1/views/workouts/*", body: body, times: times)
    }

    /// Signs in and opens today's workout from Home; `routes` say which answer it gets.
    func openWorkout(largeText: Bool = false, routes: [UITestRoute]) throws {
        try launch(.normal, largeText: largeText, routes: routes)
        signInToHome()
        let row = app.buttons[AccessibilityID.todayRow(Self.homeWorkoutId)]
        reveal(row)
        row.tap()
    }

    /// Scrolls until the element can be tapped, so clear of anything pinned over the content.
    func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        require(element, "element to scroll to", file: file, line: line)
        // A button half behind the rest bar counts as hittable, and the bar gets the tap.
        let restBar = app.descendants(matching: .any).matching(identifier: AccessibilityID.restBar).firstMatch
        for _ in 0..<30 {
            let isUnderRestBar = restBar.exists && element.frame.maxY > restBar.frame.minY - 20
            if element.isHittable && !isUnderRestBar { return }
            drag(up: isUnderRestBar || element.frame.midY > app.windows.firstMatch.frame.midY)
        }
        XCTFail("Could not scroll to the element", file: file, line: line)
    }

    func openWorkoutMenu(_ action: String) {
        let menu = app.navigationBars.buttons.matching(
            NSPredicate(format: "identifier == %@ OR label == %@", AccessibilityID.workoutMenu, "Workout actions")
        ).firstMatch
        require(menu, "workout menu")
        menu.tap()
        // By identifier: the cardio plan has an "Edit" button of its own.
        let item = app.buttons[AccessibilityID.workoutAction(action.lowercased())]
        require(item, "\(action) in the menu")
        item.tap()
    }
}

extension UITestCase {
    /// The logger's "Workout options". A toolbar menu may not carry its identifier.
    var loggerMenu: XCUIElement {
        app.navigationBars.buttons.matching(
            NSPredicate(format: "identifier == %@ OR label == %@", AccessibilityID.loggerOptions, "Workout options")
        ).firstMatch
    }
}
