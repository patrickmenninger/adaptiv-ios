import XCTest

extension UITestCase {
    /// Scrolls until all of the element is on screen. `reveal` stops when any part can be tapped, and a
    /// tap on the middle of a field that has only just appeared lands below the screen.
    func revealFully(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        require(element, "element to scroll to", file: file, line: line)
        // The home indicator's area takes taps too.
        let bottom = app.windows.firstMatch.frame.maxY - 34
        var frame = element.frame
        for _ in 0..<30 {
            let top = app.navigationBars.firstMatch.frame.maxY
            if frame.minY >= top, frame.maxY <= bottom, element.isHittable { return }
            drag(up: frame.midY > (top + bottom) / 2)
            frame = element.frame
        }
        XCTFail("Could not scroll to the element: it is at \(frame.minY)–\(frame.maxY)", file: file, line: line)
    }
}
