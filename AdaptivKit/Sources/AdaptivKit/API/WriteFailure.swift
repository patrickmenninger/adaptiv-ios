import Foundation

/// Why a write did not come back with a result. What matters to a screen is whether it may have
/// happened: a write is never resent (except the one repeat after a 401, which was refused).
public enum WriteFailure: Error, Sendable, Equatable {
    /// The server refused it (400, or another 4xx) and wrote nothing. Do not resend unchanged.
    case refused(message: String?, details: [String], issues: [APIIssue])
    /// 409: the data's current state refuses it. Show the message and reload.
    case conflict(message: String?, archivedExerciseId: UUID?)
    /// 404: the row no longer exists. Reload.
    case gone
    case signedOut
    /// The request certainly never reached the server, so nothing was written.
    case notSent(APIError?)
    /// No answer, a server error or a success that cannot be read: it may have happened. Reload before
    /// showing an error.
    case uncertain(APIError?)

    /// Whether what is on screen must be read again.
    public var requiresReload: Bool {
        switch self {
        case .conflict, .gone, .uncertain: true
        case .refused, .signedOut, .notSent: false
        }
    }

    public var userFacingError: UserFacingError {
        switch self {
        case .refused(let message, _, let issues):
            UserFacingError(api: .badRequest(message: message, details: [], issues: issues))
        case .conflict(let message, let archived):
            UserFacingError(api: .conflict(message: message, archivedExerciseId: archived))
        case .gone:
            UserFacingError(api: .notFound)
        case .signedOut:
            UserFacingError(api: .signedOut)
        case .notSent(let cause):
            if cause == .encoding {
                UserFacingError(api: .encoding)
            } else {
                UserFacingError(
                    title: "Not sent",
                    message: "The server could not be reached, so nothing was changed. Try again.",
                    isRetryable: true)
            }
        case .uncertain:
            UserFacingError(
                title: "Not sure that was saved",
                message: "The server's answer did not arrive or could not be read. Check before trying again.",
                isRetryable: false)
        }
    }

    /// `URLError` codes that mean no connection was made, so the request cannot have arrived.
    private static let neverConnected: Set<Int> = [
        URLError.Code.notConnectedToInternet.rawValue,
        URLError.Code.cannotFindHost.rawValue,
        URLError.Code.cannotConnectToHost.rawValue,
        URLError.Code.dnsLookupFailed.rawValue,
        URLError.Code.dataNotAllowed.rawValue,
        URLError.Code.internationalRoamingOff.rawValue,
    ]

    /// The failure of a request that was handed to the transport.
    static func afterSending(_ error: any Error) -> WriteFailure {
        guard let api = error as? APIError else { return .uncertain(nil) }
        if case .network(let code) = api, neverConnected.contains(code) { return .notSent(api) }
        return .uncertain(api)
    }

    /// The failure before anything was handed to the transport, such as while refreshing the token.
    static func beforeSending(_ error: any Error) -> WriteFailure {
        switch error {
        case APIError.signedOut, APIError.unauthorized: .signedOut
        default: .notSent(error as? APIError)
        }
    }

    /// The failure an error answer means.
    static func answered(_ response: HTTPResponse) -> WriteFailure {
        let error = APIError.from(response)
        switch error {
        case .badRequest(let message, let details, let issues):
            return .refused(message: message, details: details, issues: issues)
        case .conflict(let message, let archived):
            return .conflict(message: message, archivedExerciseId: archived)
        case .notFound:
            return .gone
        case .unauthorized:
            return .signedOut
        default:
            // Another 4xx, such as "too many requests", is a refusal. 408 says only that the server
            // stopped waiting.
            if (400..<500).contains(response.status), response.status != 408 {
                return .refused(message: nil, details: [], issues: [])
            }
            return .uncertain(error)
        }
    }
}

/// Like `APIError`, a description never holds a sentence from a response body.
extension WriteFailure: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        switch self {
        case .refused(_, _, let issues): "write refused (\(issues.count) issues)"
        case .conflict: "write conflict"
        case .gone: "write target gone"
        case .signedOut: "signed out"
        case .notSent(let cause): "write not sent (\(cause?.description ?? "other"))"
        case .uncertain(let cause): "write uncertain (\(cause?.description ?? "other"))"
        }
    }

    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: [:]) }
}
