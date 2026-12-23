import XCTest

/// The coach: the pending changes on Home and More, the Coach page, a review, the list of reviews and
/// the memory notes. The rules are tested in AdaptivKit.
final class CoachUITests: UITestCase {
    private static let reportId = "5eed0000-0000-4000-8000-000000000071"
    private static let olderReportId = "5eed0000-0000-4000-8000-000000000070"
    private static let noteId = "5eed0000-0000-4000-8000-000000000081"
    private static let waiting = "15 proposed changes are waiting for you"

    private func openCoach(routes: [UITestRoute] = [], largeText: Bool = false) throws {
        try launch(.normal, largeText: largeText, routes: routes)
        signInToHome()
        openFromMore("coach")
        require(element(containing: "Weekly AI review is off."), "the Coach page")
    }

    private func show(_ identifier: String) -> XCUIElement {
        let button = app.buttons[identifier]
        reveal(button)
        return button
    }

    func testPendingChangesAndTheCoachPage() throws {
        try launch(.normal)
        signInToHome()
        let line = app.buttons[AccessibilityID.homeCoachPending]
        require(line, "Home's line")
        XCTAssertTrue(line.label.contains(Self.waiting), line.label)
        scrollTo(line)
        snap("220-home-coach-line")

        openTab("More")
        let row = app.buttons[AccessibilityID.moreRow("coach")]
        scrollTo(row)
        XCTAssertTrue(row.label.contains(Self.waiting), row.label)
        snap("221-more-coach-count")

        openTab("Home")
        reveal(line)
        line.tap()
        require(app.navigationBars["Coach"], "the Coach page")
        require(element(containing: "Weekly AI review is off."), "why reviews are paused")
        snap("222-coach-top")
        reveal(element(containing: "Latest review"))
        snap("223-coach-latest")
        reveal(element(containing: "Fictional: I want to keep it."))
        snap("224-coach-history")
        XCTAssertEqual(try recordedWrites().count, 0)
    }

    func testReviewWithFormattedText() throws {
        try openCoach()
        show(AccessibilityID.coachFullReport).tap()
        require(app.navigationBars["Coach review"], "the review")
        require(element(containing: "Full report"), "its text")
        snap("225-coach-report-top")
        reveal(element(containing: "Bench moved up"))
        snap("226-coach-report-lists")
        reveal(element(containing: "6 x 800 m"))
        snap("227-coach-report-code")
        reveal(element(containing: "Fuel the long ride"))
        snap("228-coach-report-recommendations")
    }

    func testListOfReviews() throws {
        let more = try changedAnswer("coach") { $0["hasMoreEarlier"] = true }
        try openCoach(routes: [UITestRoute("GET /v1/views/coach", body: more)])
        show(AccessibilityID.coachOlderReviews).tap()
        require(element(containing: "No older reviews"), "an empty older page")
        snap("229-coach-reviews-none-older")
        show(AccessibilityID.pageNewest).tap()
        require(app.buttons[AccessibilityID.coachReview(Self.olderReportId)], "the newest reviews")
        snap("230-coach-reviews")
        show(AccessibilityID.coachReview(Self.reportId)).tap()
        require(app.navigationBars["Coach review"], "the review")
    }

    func testMemoryWithADelete() throws {
        try launch(.normal)
        signInToHome()
        openFromMore("coachMemory")
        let title = element(containing: "Shoulder gets sore")
        require(title, "the notes")
        snap("231-coach-memory")

        show(AccessibilityID.coachMemoryDelete(Self.noteId)).tap()
        let confirm = show(AccessibilityID.coachMemoryConfirm(Self.noteId))
        snap("232-coach-memory-confirm")
        XCTAssertEqual(try recordedWrites().count, 0)
        confirm.tap()
        requireGone(confirm, "the note's buttons")
        requireGone(title, "the deleted note")
        require(element(containing: "Note deleted."), "what happened")
        XCTAssertEqual(try recordedWrites().map(\.path), ["/v1/coach/memory/\(Self.noteId)/delete"])

        show(AccessibilityID.coachMemoryRetired).tap()
        reveal(element(containing: "No longer used: No longer true"))
        snap("233-coach-memory-retired")
    }

    func testLargeText() throws {
        try fullRunOnly()
        try openCoach(largeText: true)
        snap("234-coach-large-text")
        show(AccessibilityID.coachFullReport).tap()
        require(app.navigationBars["Coach review"], "the review")
        snap("235-coach-report-large-text")
    }
}
