import XCTest

/// The Calendar tab: the week, the month, the day sheet, moving between ranges and large text.
/// The recorded answers are about the week of 2026-12-22, whatever the real date is.
final class CalendarUITests: UITestCase {
    private static let swimId = "5f9a4015-9f81-42e9-8d53-1a6f5e48e59d"
    private static let runId = "3f87add7-281b-4165-a0e9-3c99290bc998"
    private static let longRunId = "935a0a92-3282-42b9-9461-e9cb124c7daa"
    private static let activityId = "5eed0000-0000-4000-8000-000000000051"

    private var range: XCUIElement { app.buttons[AccessibilityID.calendarRange] }
    private var previous: XCUIElement { app.buttons[AccessibilityID.calendarPrevious] }
    private var next: XCUIElement { app.buttons[AccessibilityID.calendarNext] }
    private var month: XCUIElement { app.segmentedControls.buttons["Month"] }
    private var closeDay: XCUIElement { app.buttons[AccessibilityID.daySheetClose] }
    private var openWeek: XCUIElement { app.buttons[AccessibilityID.daySheetOpenWeek] }
    private var reviewLine: XCUIElement { app.buttons[AccessibilityID.calendarReview(Self.activityId)] }
    private var consistency: XCUIElement { element(containing: "Last 12 weeks, one square per day") }

    private func entry(_ id: String) -> XCUIElement { app.buttons[AccessibilityID.calendarEntry(id)] }
    private func cell(_ date: String) -> XCUIElement { app.buttons[AccessibilityID.calendarCell(date)] }

    private func requireRange(_ text: String) {
        require(app.buttons.matching(identifier: AccessibilityID.calendarRange)
            .matching(NSPredicate(format: "label == %@", text)).firstMatch, "range \(text)")
    }

    private func openCalendar() {
        signInToHome()
        openTab("Calendar")
        require(range, "calendar header")
    }

    func testWeekMonthAndDaySheet() throws {
        // The run is not a recorded workout, so it is given the recorded cardio one.
        let run = UITestRoute("GET /v1/views/workouts/\(Self.runId)", fixture: "workout-cardio")
        try launch(.normal, routes: [run])
        openCalendar()
        requireRange("21 – 27 December")
        require(entry(Self.swimId), "Monday's swim")
        XCTAssertTrue(entry(Self.swimId).label.contains("Done"), entry(Self.swimId).label)
        require(reviewLine, "review line")
        require(element(containing: "1 h 02 done"), "week totals")
        snap("60-calendar-week")

        scrollTo(entry(Self.runId))
        entry(Self.runId).tap()
        require(app.staticTexts["Run Intervals, 6 x 800 m"], "workout screen")
        app.navigationBars.buttons.firstMatch.tap()
        require(range, "calendar again")
        scrollTo(entry(Self.longRunId))
        snap("61-calendar-week-end")

        scrollTo(month)
        month.tap()
        requireRange("December 2026")
        // Until the month answers, the grid holds the week that was already loaded.
        require(consistency, "month answer")
        let today = cell("2026-12-22")
        require(today, "today's cell")
        XCTAssertEqual(
            today.label, "Tuesday, December 22, 2026, today, planned, 1 Garmin activity to review")
        XCTAssertEqual(
            cell("2026-12-01").label, "Tuesday, December 1, 2026, Hard effort (app estimate), missed")
        snap("62-calendar-month")

        scrollTo(consistency)
        XCTAssertTrue(consistency.label.contains("77 of 89 planned sessions done"), consistency.label)
        snap("63-calendar-consistency")

        scrollTo(cell("2026-12-15"))
        cell("2026-12-15").tap()
        require(element(containing: "Very hard · app estimate"), "effort chip")
        require(element(containing: "Night before · Garmin"), "night values")
        snap("64-day-sheet-done")
        closeDay.tap()
        requireGone(closeDay, "day sheet")

        scrollTo(today)
        today.tap()
        require(reviewLine, "review line in the sheet")
        require(element(containing: "2 planned"), "summary")
        snap("65-day-sheet-review")
        reviewLine.tap()
        let close = app.buttons[AccessibilityID.reviewClose]
        require(app.buttons[AccessibilityID.reviewAdd], "review actions over the day sheet")
        snap("66-day-sheet-review-open")
        close.tap()
        requireGone(close, "review sheet")

        require(openWeek, "day sheet still open")
        openWeek.tap()
        requireGone(closeDay, "day sheet")
        requireRange("21 – 27 December")
        require(entry(Self.swimId), "week view")
        snap("67-calendar-week-from-day")
    }

    func testMovingBetweenWeeks() throws {
        let route = "GET /v1/views/calendar"
        try launch(
            .normal,
            routes: [
                UITestRoute(route, times: 1),
                UITestRoute(route, body: try weekAnswer(movedBy: 7), times: 1),
                UITestRoute(route, times: 1),
                UITestRoute(route, hang: true, times: 1),
                UITestRoute(route, status: 500, times: 1),
                UITestRoute(route, body: try weekAnswer(movedBy: -14), times: 1),
            ])
        openCalendar()
        requireRange("21 – 27 December")

        next.tap()
        requireRange("28 Dec – 3 Jan")
        require(element(containing: "Rest day"), "the day without a workout")
        snap("68-calendar-next-week")

        previous.tap()
        requireRange("21 – 27 December")
        require(entry(Self.runId), "this week again")

        // Never answered: the days are blank, not rest days.
        previous.tap()
        requireRange("14 – 20 December")
        require(element(containing: "Monday, December 14, not loaded"), "blank day")
        XCTAssertFalse(element(containing: "Rest day").exists)
        XCTAssertFalse(entry(Self.runId).exists)
        snap("69-calendar-loading-week")

        previous.tap()
        requireRange("7 – 13 December")
        require(app.staticTexts["Something went wrong"], "error")
        XCTAssertFalse(element(containing: "Rest day").exists)
        snap("70-calendar-error")
        retryButton.tap()
        require(entry(Self.swimId), "the week after the retry")

        app.buttons[AccessibilityID.calendarAdd].tap()
        require(element(containing: "Planning a workout comes in a later update."), "new workout screen")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openCalendar()
        require(entry(Self.swimId), "week")
        snap("71-calendar-large-text-week")
        scrollTo(entry(Self.runId))
        snap("72-calendar-large-text-today")

        scrollTo(month)
        month.tap()
        require(consistency, "month answer")
        snap("73-calendar-large-text-month")
        scrollTo(consistency)
        snap("74-calendar-large-text-consistency")

        scrollTo(cell("2026-12-22"))
        cell("2026-12-22").tap()
        require(openWeek, "day sheet")
        snap("75-day-sheet-large-text")
    }

    /// The recorded week moved by some days, without its Thursday.
    private func weekAnswer(movedBy days: Int) throws -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        func moved(_ value: Any?) -> String {
            guard let text = value as? String, let date = format.date(from: text) else { return "" }
            return format.string(from: date.addingTimeInterval(Double(days) * 86_400))
        }
        return try changedAnswer("calendar-week") { view in
            for key in ["date", "from", "to"] { view[key] = moved(view[key]) }
            let entries = view["entries"] as? [[String: Any]] ?? []
            view["entries"] = entries.filter { $0["date"] as? String != "2026-12-24" }.map { entry in
                var entry = entry
                entry["date"] = moved(entry["date"])
                return entry
            }
        }
    }
}
