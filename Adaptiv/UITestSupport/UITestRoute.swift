#if DEBUG
import Foundation

/// A UI test's change to what the mock answers on one route, handed over in the launch environment.
/// Compiled into the app and into the UI tests. Without `status`, `fixture` or `body` the usual answer
/// is given, so that a route can only be delayed.
struct UITestRoute: Codable, Sendable {
    /// Method and path below the API's base, for example "GET /v1/views/calendar" or
    /// "POST /v1/workouts/*/skip". "*" stands for one path segment; the query is not compared.
    var route: String
    var status: Int?
    /// The name of a recorded answer, without ".json".
    var fixture: String?
    var body: String?
    var delaySeconds: Double?
    /// Never answer.
    var hang: Bool?
    /// Only for the first requests; nil for all. `times: 1` with a status fails the first try.
    var times: Int?

    init(
        _ route: String, status: Int? = nil, fixture: String? = nil, body: String? = nil,
        delaySeconds: Double? = nil, hang: Bool? = nil, times: Int? = nil
    ) {
        self.route = route
        self.status = status
        self.fixture = fixture
        self.body = body
        self.delaySeconds = delaySeconds
        self.hang = hang
        self.times = times
    }
}

/// A notification or Live Activity the app would have made, one JSON object per line of the file the
/// test names.
struct UITestSignal: Codable, Sendable {
    /// "ask", "schedule" or "remove" of a notification; "start", "update" or "end" of an activity.
    let kind: String
    /// The notification's identifier, or the session of an activity.
    let id: String
    /// When the rest ends, in seconds since 1970.
    var endsAt: Double?
    var body: String?
}

/// A write the mock received, one JSON object per line of the file the test names.
struct UITestWrite: Codable, Sendable {
    let method: String
    let path: String
    let body: String
}
#endif
