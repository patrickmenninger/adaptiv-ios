import XCTest

extension UITestCase {
    /// A recorded answer with some values changed, for a route body.
    func changedAnswer(_ name: String, _ change: (inout [String: Any]) -> Void) throws -> String {
        let directory = try XCTUnwrap(Bundle(for: UITestCase.self).resourceURL, "no resources in the test bundle")
        let data = try Data(contentsOf: directory.appending(path: "\(name).json"))
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        change(&object)
        return String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    /// Signs in and waits until Home shows its content.
    func signInToHome() {
        signIn()
        requireHome()
    }

    func requireHome() {
        require(app.staticTexts["This week"], "Home content")
    }
}
