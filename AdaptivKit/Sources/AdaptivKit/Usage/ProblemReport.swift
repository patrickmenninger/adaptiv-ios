import Foundation

/// A failure on the phone, for the server's log (`POST /v1/log`): a class and a place, never a message, a
/// value or anything typed.
public struct ProblemReport: Codable, Sendable, Equatable {
    public enum Event: String, Codable, Sendable {
        case error = "client.error"
        /// The server refused what the app sent, so the two disagree about a rule.
        case writeRejected = "client.write.rejected"
    }

    public let event: Event
    public let route: String?
    public let errorName: String?
    public let errorCode: String?

    public init(_ event: Event, route: String? = nil, errorName: String? = nil, errorCode: String? = nil) {
        self.event = event
        self.route = route.map { String(Self.withoutIds($0).prefix(200)) }
        self.errorName = errorName.map { String($0.prefix(100)) }
        self.errorCode = errorCode.map { String($0.prefix(50)) }
    }

    /// "v1/goals/<uuid>/update" to "v1/goals/:id/update".
    static func withoutIds(_ path: String) -> String {
        path.split(separator: "/", omittingEmptySubsequences: false)
            .map { UUID(uuidString: String($0)) == nil ? String($0) : ":id" }
            .joined(separator: "/")
    }

    /// What is worth reporting of a failed call; nil for what needs no fix in the app: no connection, a
    /// sign-out, and server errors, which the server logs itself.
    static func of(_ error: APIError, path: String, isWrite: Bool) -> ProblemReport? {
        switch error {
        case .decoding(let context):
            ProblemReport(.error, route: path, errorName: "decoding", errorCode: context)
        case .encoding:
            ProblemReport(.error, route: path, errorName: "encoding")
        case .badRequest(_, _, let issues) where isWrite:
            ProblemReport(.writeRejected, route: path, errorName: "badRequest", errorCode: "\(issues.count) issues")
        case .badRequest:
            ProblemReport(.error, route: path, errorName: "badRequest")
        case .unauthorized, .notFound, .conflict, .server, .network, .signedOut:
            nil
        }
    }
}

extension APIClient {
    private struct ProblemLogged: Decodable {
        let ok: Bool
    }

    /// Fire and forget: a report that fails is dropped, and is not reported itself.
    public func report(_ problem: ProblemReport) async {
        _ = try? await withoutReports.post("v1/log", body: problem, as: ProblemLogged.self)
    }
}
