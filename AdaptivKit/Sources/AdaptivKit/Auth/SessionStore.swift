import Foundation

public enum SessionStoreError: Error, Sendable, Equatable {
    /// A Keychain call failed with this `OSStatus`.
    case keychain(status: Int32)
    /// The stored data is not a session.
    case invalidData
    case other
}

/// Where the session is kept between launches.
public protocol SessionStore: Sendable {
    func load() throws -> AuthSession?
    /// Adds or replaces the stored session.
    func save(_ session: AuthSession) throws
    /// Removes it. Removing nothing is not an error.
    func clear() throws
}

/// For tests and previews.
public final class InMemorySessionStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var session: AuthSession?

    public init(_ session: AuthSession? = nil) {
        self.session = session
    }

    public func load() throws -> AuthSession? { lock.withLock { session } }
    public func save(_ session: AuthSession) throws { lock.withLock { self.session = session } }
    public func clear() throws { lock.withLock { session = nil } }
}
