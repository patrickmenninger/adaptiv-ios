import Foundation

/// What a screen says about a failed load or write.
public struct UserFacingError: Sendable, Equatable {
    public let title: String
    public let message: String
    /// Whether doing the same thing again can help.
    public let isRetryable: Bool

    public init(title: String, message: String, isRetryable: Bool) {
        self.title = title
        self.message = message
        self.isRetryable = isRetryable
    }

    /// Nil for a cancellation, which is not an error to show.
    public init?(_ error: any Error) {
        if error is CancellationError { return nil }
        if let urlError = error as? URLError, urlError.code == .cancelled { return nil }
        switch error {
        case let apiError as APIError:
            self.init(api: apiError)
        case let failure as WriteFailure:
            self = failure.userFacingError
        case is SessionStoreError:
            self.init(
                title: "Sign-in storage unavailable",
                message: "The saved sign-in could not be read or written. Try again.",
                isRetryable: true)
        default:
            self.init(title: "Something went wrong", message: "Please try again.", isRetryable: true)
        }
    }

    init(api error: APIError) {
        switch error {
        case .network:
            self.init(
                title: "Can't reach the server",
                message: "The server could not be reached. Check your connection and try again.",
                isRetryable: true)
        case .server:
            self.init(
                title: "Something went wrong",
                message: "The server could not complete the request. Try again shortly.",
                isRetryable: true)
        case .notFound:
            self.init(
                title: "Not found",
                message: "This no longer exists. It may have been deleted.",
                isRetryable: false)
        case .conflict(let message, _):
            self.init(
                title: "This has changed",
                message: Self.text(message) ?? "It was changed somewhere else. Reload and try again.",
                isRetryable: false)
        case .badRequest(let message, _, _):
            self.init(
                title: "Not accepted",
                message: Self.text(message) ?? "The server did not accept the request.",
                isRetryable: false)
        case .decoding:
            self.init(
                title: "Unexpected answer",
                message: "The server's answer could not be read. Try again, or update the app.",
                isRetryable: true)
        case .encoding:
            self.init(
                title: "Not sent",
                message: "The request could not be prepared, so nothing was sent.",
                isRetryable: false)
        case .unauthorized, .signedOut:
            self.init(title: "You were signed out", message: "Sign in again.", isRetryable: false)
        }
    }

    private static func text(_ serverMessage: String?) -> String? {
        guard let serverMessage, !serverMessage.isEmpty else { return nil }
        return serverMessage
    }
}

/// The sentence the sign-in screen shows for a failed attempt.
public enum SignInFailureText {
    static let storage =
        "You were not signed in because the sign-in could not be saved on this iPhone. Try again."

    /// Nil for a cancellation.
    public static func message(for error: any Error) -> String? {
        switch error {
        case is CancellationError: nil
        case let signInError as SignInError: signInError.message
        case is SessionStoreError: storage
        default: SignInError.unavailable.message
        }
    }
}
