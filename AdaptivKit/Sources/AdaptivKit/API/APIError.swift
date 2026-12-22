import Foundation

/// One step of an issue path: a field name or a list index.
public enum IssuePathComponent: Sendable, Hashable, Decodable {
    case key(String)
    case index(Int)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let index = try? container.decode(Int.self) {
            self = .index(index)
        } else {
            self = .key(try container.decode(String.self))
        }
    }
}

public struct APIIssue: Sendable, Hashable, Decodable {
    public let path: [IssuePathComponent]

    public init(path: [IssuePathComponent]) {
        self.path = path
    }
}

/// Failures of API calls, following the `ErrorBody` contract of the API.
///
/// `message` and `details` are sentences for the screen. Descriptions (and `dump`) leave them out,
/// so nothing from a response body reaches a log by accident.
public enum APIError: Error, Sendable, Equatable {
    case unauthorized
    case badRequest(message: String?, details: [String], issues: [APIIssue])
    case notFound
    case conflict(message: String?, archivedExerciseId: UUID?)
    /// Any other non-success status, including 502, 503 and 504 from the gateway.
    case server(status: Int)
    /// No answer arrived. `code` is a `URLError` code.
    case network(code: Int)
    /// A success answer could not be read. `context` names the type and field, never a value.
    case decoding(context: String)
    /// The request body could not be encoded; nothing was sent.
    case encoding
    case signedOut
}

extension APIError: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        switch self {
        case .unauthorized: "unauthorized"
        case .badRequest(_, _, let issues): "bad request (\(issues.count) issues)"
        case .notFound: "not found"
        case .conflict: "conflict"
        case .server(let status): "server error (status \(status))"
        case .network(let code): "network failure (code \(code))"
        case .decoding(let context): "decoding failure (\(context))"
        case .encoding: "encoding failure"
        case .signedOut: "signed out"
        }
    }

    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}

private struct ErrorBody: Decodable {
    var message: String?
    var details: [String]?
    var issues: [APIIssue]?
    var archivedExerciseId: String?

    enum CodingKeys: String, CodingKey {
        case message, details, issues
        case archivedExerciseId = "archived_exercise_id"
    }
}

extension APIError {
    /// The error for a non-success response. The body may be empty or not JSON.
    static func from(_ response: HTTPResponse) -> APIError {
        let body = try? JSONDecoder().decode(ErrorBody.self, from: response.data)
        switch response.status {
        case 400:
            return .badRequest(
                message: body?.message, details: body?.details ?? [], issues: body?.issues ?? [])
        case 401: return .unauthorized
        case 404: return .notFound
        case 409:
            return .conflict(
                message: body?.message,
                archivedExerciseId: body?.archivedExerciseId.flatMap { UUID(uuidString: $0) })
        default: return .server(status: response.status)
        }
    }

    static func decodingFailure(_ error: any Error, type: Any.Type) -> APIError {
        var context = "\(type)"
        if let decodingError = error as? DecodingError {
            let path: [any CodingKey]
            switch decodingError {
            case .typeMismatch(_, let info): path = info.codingPath
            case .valueNotFound(_, let info): path = info.codingPath
            case .keyNotFound(let key, let info): path = info.codingPath + [key]
            case .dataCorrupted(let info): path = info.codingPath
            @unknown default: path = []
            }
            if !path.isEmpty {
                context += " at " + path.map(\.stringValue).joined(separator: ".")
            }
        }
        return .decoding(context: context)
    }
}
