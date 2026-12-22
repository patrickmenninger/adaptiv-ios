import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Owns the Supabase session: restore, sign in, sign out and token refresh.
public actor AuthClient {
    /// A token this close to its expiry is refreshed before use.
    private static let refreshMargin: TimeInterval = 60

    private let configuration: AdaptivConfiguration
    private let store: any SessionStore
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date

    private var session: AuthSession?
    private var isRestored = false
    /// The session in memory is newer than the stored one and must be saved before it is used.
    private var needsSave = false
    /// Changes whenever a sign-in starts or ends. A refresh only applies to its own generation.
    private var generation = 0
    /// Counts sign-in and sign-out calls, so a slow sign-in cannot undo a later call.
    private var intent = 0
    private var inFlight: (generation: Int, task: Task<AuthSession, any Error>)?
    private var listeners: [UUID: AsyncStream<AuthState>.Continuation] = [:]
    private var lastEmitted: AuthState?

    /// The latest Keychain failure that no call could throw to its caller.
    public private(set) var lastStorageError: SessionStoreError?
    /// How many callers have joined a refresh. For tests.
    private(set) var refreshWaiterCount = 0

    public init(
        configuration: AdaptivConfiguration,
        store: any SessionStore,
        transport: any HTTPTransport = URLSessionTransport(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.configuration = configuration
        self.store = store
        self.transport = transport
        self.now = now
    }

    // MARK: - State

    /// Reads the stored session. Call at launch; it throws if the store cannot be read.
    @discardableResult
    public func restore() throws -> AuthState {
        try restoreIfNeeded()
        return state
    }

    /// The current state, then every change. Each call makes an independent stream.
    /// If the store cannot be read the first value is `signedOut` and `lastStorageError` says why.
    public func authStates() -> AsyncStream<AuthState> {
        do {
            try restoreIfNeeded()
        } catch {
            // Recorded in `lastStorageError` by `restoreIfNeeded`.
        }
        let (stream, continuation) = AsyncStream.makeStream(of: AuthState.self)
        let id = UUID()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeListener(id) }
        }
        continuation.yield(state)
        return stream
    }

    private var state: AuthState {
        guard let session else { return .signedOut }
        return .signedIn(userId: session.userId, email: session.email)
    }

    private func removeListener(_ id: UUID) {
        listeners[id] = nil
    }

    private func emit() {
        let current = state
        guard current != lastEmitted else { return }
        lastEmitted = current
        for listener in listeners.values { listener.yield(current) }
    }

    private func restoreIfNeeded() throws {
        guard !isRestored else { return }
        do {
            session = try store.load()
        } catch {
            let failure = Self.storeError(error)
            lastStorageError = failure
            throw failure
        }
        isRestored = true
        emit()
    }

    private static func storeError(_ error: any Error) -> SessionStoreError {
        error as? SessionStoreError ?? .other
    }

    private func persistIfNeeded() throws {
        guard needsSave, let session else { return }
        do {
            try store.save(session)
        } catch {
            let failure = Self.storeError(error)
            lastStorageError = failure
            throw failure
        }
        needsSave = false
    }

    // MARK: - Sign in and out

    /// Throws `SignInError`, `SessionStoreError` if the session cannot be saved, or
    /// `CancellationError` if cancelled or overtaken by a later sign-in or sign-out.
    @discardableResult
    public func signIn(email: String, password: String) async throws -> AuthState {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty else { throw SignInError.invalidCredentials }
        intent += 1
        let myIntent = intent

        let response: HTTPResponse
        do {
            let request = try tokenRequest(
                grantType: "password", body: ["email": email, "password": password])
            response = try await performSend(request, using: transport)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw SignInError.unreachable
        }
        guard myIntent == intent else { throw CancellationError() }

        if (400..<500).contains(response.status), response.status != 429 {
            throw SignInError.invalidCredentials
        }
        guard (200..<300).contains(response.status),
            let new = makeSession(from: response.data, previous: nil)
        else { throw SignInError.unavailable }

        do {
            try store.save(new)
        } catch {
            throw Self.storeError(error)
        }
        generation += 1
        inFlight = nil
        session = new
        needsSave = false
        isRestored = true
        lastStorageError = nil
        emit()
        return state
    }

    /// Always ends the local session, then tells the server to end this device's session.
    @discardableResult
    public func signOut() async -> SignOutResult {
        do {
            try restoreIfNeeded()
        } catch {
            // The stored item is removed below; the failure is in `lastStorageError`.
        }
        let token = session?.accessToken
        intent += 1
        let storageError = endSession()

        guard let token else { return SignOutResult(serverError: nil, storageError: storageError) }
        var serverError: APIError?
        do {
            var request = URLRequest(
                url: try makeURL(
                    base: configuration.supabaseURL, path: "auth/v1/logout",
                    query: [URLQueryItem(name: "scope", value: "local")]))
            request.httpMethod = "POST"
            request.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let response = try await performSend(request, using: transport)
            if !(200..<300).contains(response.status) {
                serverError = APIError.from(response)
            }
        } catch let error as APIError {
            serverError = error
        } catch {
            serverError = .network(code: URLError.Code.cancelled.rawValue)
        }
        return SignOutResult(serverError: serverError, storageError: storageError)
    }

    private func endSession() -> SessionStoreError? {
        generation += 1
        inFlight = nil
        session = nil
        needsSave = false
        isRestored = true
        var failure: SessionStoreError?
        do {
            try store.clear()
        } catch {
            failure = Self.storeError(error)
        }
        lastStorageError = failure
        emit()
        return failure
    }

    // MARK: - Tokens

    /// A token that is not about to expire, refreshing first if needed.
    func accessToken() async throws -> AccessToken {
        try restoreIfNeeded()
        guard let current = session else { throw APIError.signedOut }
        if current.expiresAt.timeIntervalSince(now()) <= Self.refreshMargin {
            return try await refreshedToken()
        }
        try persistIfNeeded()
        return AccessToken(value: current.accessToken, generation: generation)
    }

    /// The token to use after the API rejected `failed`. Refreshes only if nobody else has.
    func accessToken(afterRejectionOf failed: AccessToken) async throws -> AccessToken {
        // A different sign-in must not replay the earlier user's request.
        guard failed.generation == generation, let current = session else { throw APIError.signedOut }
        if current.accessToken != failed.value {
            try persistIfNeeded()
            return AccessToken(value: current.accessToken, generation: generation)
        }
        return try await refreshedToken()
    }

    /// Joins the refresh in flight or starts one. Supabase rotates refresh tokens, so there is
    /// never more than one. The task is unstructured: cancelling a caller does not cancel it.
    private func refreshedToken() async throws -> AccessToken {
        guard let current = session else { throw APIError.signedOut }
        let started = generation
        let task: Task<AuthSession, any Error>
        if let inFlight, inFlight.generation == started {
            task = inFlight.task
        } else {
            task = Task { try await self.performRefresh(of: current, generation: started) }
            inFlight = (started, task)
        }
        refreshWaiterCount += 1
        let new = try await task.value
        try Task.checkCancellation()
        guard generation == started else { throw APIError.signedOut }
        return AccessToken(value: new.accessToken, generation: started)
    }

    private func performRefresh(of old: AuthSession, generation started: Int) async throws -> AuthSession {
        defer {
            if inFlight?.generation == started { inFlight = nil }
        }
        let request = try tokenRequest(
            grantType: "refresh_token", body: ["refresh_token": old.refreshToken])
        let response = try await performSend(request, using: transport)
        // Signed out or signed in again meanwhile: the answer belongs to a dead session.
        guard generation == started else { throw APIError.signedOut }

        if (400..<500).contains(response.status), response.status != 429 {
            _ = endSession()  // A failure is kept in `lastStorageError`.
            throw APIError.signedOut
        }
        guard (200..<300).contains(response.status) else {
            throw APIError.server(status: response.status)
        }
        guard let new = makeSession(from: response.data, previous: old) else {
            throw APIError.decoding(context: "token response")
        }
        // Kept even if saving fails: the old refresh token is already used up.
        session = new
        needsSave = true
        emit()
        try persistIfNeeded()
        return new
    }

    // MARK: - Supabase Auth requests

    private func tokenRequest(grantType: String, body: [String: String]) throws -> URLRequest {
        var request = URLRequest(
            url: try makeURL(
                base: configuration.supabaseURL, path: "auth/v1/token",
                query: [URLQueryItem(name: "grant_type", value: grantType)]))
        request.httpMethod = "POST"
        request.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            request.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw APIError.encoding
        }
        return request
    }

    private struct TokenResponse: Decodable {
        struct User: Decodable {
            let id: String
            let email: String?
        }

        let access_token: String
        let refresh_token: String
        let expires_at: Double?
        let expires_in: Double?
        let user: User?
    }

    private func makeSession(from data: Data, previous: AuthSession?) -> AuthSession? {
        guard let response = try? JSONDecoder().decode(TokenResponse.self, from: data),
            let userId = response.user?.id ?? previous?.userId
        else { return nil }
        let expiresAt: Date
        if let at = response.expires_at {
            expiresAt = Date(timeIntervalSince1970: at)
        } else if let lifetime = response.expires_in {
            expiresAt = now().addingTimeInterval(lifetime)
        } else {
            return nil
        }
        return AuthSession(
            accessToken: response.access_token,
            refreshToken: response.refresh_token,
            expiresAt: expiresAt,
            userId: userId,
            email: response.user?.email ?? previous?.email ?? "")
    }
}
