import Foundation

/// A Supabase session. The tokens never appear in descriptions or `dump`.
public struct AuthSession: Sendable, Equatable, Codable {
    let accessToken: String
    let refreshToken: String
    public let expiresAt: Date
    public let userId: String
    public let email: String

    init(accessToken: String, refreshToken: String, expiresAt: Date, userId: String, email: String) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
        self.userId = userId
        self.email = email
    }
}

extension AuthSession: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { "AuthSession(userId: \(userId), tokens: redacted)" }
    public var debugDescription: String { description }
    public var customMirror: Mirror {
        Mirror(self, children: ["userId": userId, "expiresAt": expiresAt])
    }
}

/// An access token handed to a request, tied to the sign-in it came from.
struct AccessToken: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let value: String
    let generation: Int

    var description: String { "AccessToken(redacted)" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}

public enum AuthState: Sendable, Equatable {
    case signedOut
    case signedIn(userId: String, email: String)
}

/// Sign-in failures, with the same sentences as the web app.
public enum SignInError: Error, Sendable, Equatable, LocalizedError {
    case invalidCredentials
    case unavailable
    case unreachable

    public var message: String {
        switch self {
        case .invalidCredentials: "Invalid email or password"
        case .unavailable: "Sign-in is temporarily unavailable. Try again shortly."
        case .unreachable:
            "You were not signed in because the server could not be reached. Check your connection and try again."
        }
    }

    public var errorDescription: String? { message }
}

/// What did not work while signing out. The app is signed out in either case.
public struct SignOutResult: Sendable, Equatable {
    /// The server was not told, so the session may stay valid there.
    public let serverError: APIError?
    /// The stored session could not be removed, so it could be restored at the next launch.
    public let storageError: SessionStoreError?

    public var succeeded: Bool { serverError == nil && storageError == nil }
}
