import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let signedIn = AuthState.signedIn(userId: "user-1", email: "me@example.test")

/// Refresh answers with generation 2; the API accepts whatever it gets.
private let refreshing: StubTransport.Handler = { request in
    request.isRefresh ? tokenReply(2) : okReply
}

private final class FailingStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var failures: Int
    let inner: InMemorySessionStore

    init(_ session: AuthSession?, failures: Int = .max) {
        inner = InMemorySessionStore(session)
        self.failures = failures
    }

    func load() throws -> AuthSession? { try inner.load() }

    func save(_ session: AuthSession) throws {
        let fail = lock.withLock {
            defer { if failures > 0 { failures -= 1 } }
            return failures > 0
        }
        if fail { throw SessionStoreError.keychain(status: -1) }
        try inner.save(session)
    }

    func clear() throws { throw SessionStoreError.keychain(status: -2) }
}

@Suite struct AuthClientTests {
    @Test func signsInAndSaves() async throws {
        let h = Harness(stored: nil) { _ in tokenReply(1) }
        #expect(try await h.auth.signIn(email: " me@example.test ", password: "pw") == signedIn)
        let request = try #require(await h.transport.requests.first)
        #expect(request.url?.absoluteString == "https://project.example.test/auth/v1/token?grant_type=password")
        #expect(request.value(forHTTPHeaderField: "apikey") == "anon-placeholder")
        let body = try JSONDecoder().decode([String: String].self, from: try #require(request.httpBody))
        #expect(body == ["email": "me@example.test", "password": "pw"])
        #expect(try h.store.load() == session(1))
    }

    @Test func prefersExpiresAt() async throws {
        let at = Int(startTime.timeIntervalSince1970) + 500
        let h = Harness(stored: nil) { _ in tokenReply(1, expiresAt: at) }
        try await h.auth.signIn(email: "me@example.test", password: "pw")
        #expect(try h.store.load()?.expiresAt == Date(timeIntervalSince1970: Double(at)))
    }

    @Test(arguments: [
        (400, SignInError.invalidCredentials), (401, .invalidCredentials), (422, .invalidCredentials),
        (429, .unavailable), (500, .unavailable), (503, .unavailable),
    ])
    func mapsSignInFailures(status: Int, expected: SignInError) async throws {
        let h = Harness(stored: nil) { _ in reply(status, #"{"error":"x"}"#) }
        await #expect(throws: expected) { try await h.auth.signIn(email: "a@b.test", password: "pw") }
        #expect(try await h.auth.restore() == .signedOut)
    }

    @Test func signInOfflineAndEmptyFields() async throws {
        let h = Harness(stored: nil) { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: SignInError.unreachable) {
            try await h.auth.signIn(email: "a@b.test", password: "pw")
        }
        await #expect(throws: SignInError.invalidCredentials) {
            try await h.auth.signIn(email: "  ", password: "pw")
        }
        await #expect(throws: SignInError.invalidCredentials) {
            try await h.auth.signIn(email: "a@b.test", password: "")
        }
        #expect(await h.transport.requests.count == 1)
        #expect(
            SignInError.unreachable.message
                == "You were not signed in because the server could not be reached. Check your connection and try again.")
    }

    @Test func signInSurfacesSaveFailure() async throws {
        let transport = StubTransport { _ in tokenReply(1) }
        let auth = AuthClient(configuration: configuration, store: FailingStore(nil), transport: transport)
        await #expect(throws: SessionStoreError.keychain(status: -1)) {
            try await auth.signIn(email: "a@b.test", password: "pw")
        }
        #expect(try await auth.restore() == .signedOut)
    }

    @Test func signOutDuringSignInWins() async throws {
        let gate = Gate()
        let h = Harness(stored: nil) { _ in
            await gate.wait()
            return tokenReply(1)
        }
        let signIn = Task { try await h.auth.signIn(email: "a@b.test", password: "pw") }
        await gate.waitForArrival()
        await h.auth.signOut()
        await gate.open()
        await #expect(throws: CancellationError.self) { try await signIn.value }
        #expect(try h.store.load() == nil)
    }

    @Test(arguments: [TimeInterval(59), 60, 0, -100])
    func refreshesBeforeUseWhenNearOrPastExpiry(remaining: TimeInterval) async throws {
        let h = Harness(stored: session(1, expiresIn: remaining), handler: refreshing)
        let _: Answer = try await h.api.get("v1/x")
        let requests = await h.transport.requests
        #expect(requests.count == 2)
        #expect(requests[0].isRefresh)
        #expect(requests[0].httpBody == Data(#"{"refresh_token":"refresh-1"}"#.utf8))
        #expect(requests[1].bearer == "Bearer access-2")
        #expect(try h.store.load()?.refreshToken == "refresh-2")
    }

    @Test func doesNotRefreshEarly() async throws {
        let h = Harness(stored: session(1, expiresIn: 61), handler: refreshing)
        let _: Answer = try await h.api.get("v1/x")
        #expect(await h.transport.refreshCount == 0)
        h.clock.advance(2)
        let _: Answer = try await h.api.get("v1/x")
        #expect(await h.transport.refreshCount == 1)
    }

    @Test func parallelCallsShareOneRefreshEvenWhenOneIsCancelled() async throws {
        let gate = Gate()
        let h = Harness(stored: session(1, expiresIn: 0)) { request in
            guard request.isRefresh else { return okReply }
            await gate.wait()
            return tokenReply(2)
        }
        let calls = (0..<12).map { _ in
            Task { () async throws -> Answer in try await h.api.get("v1/x") }
        }
        await gate.waitForArrival()
        while await h.auth.refreshWaiterCount < 12 { await Task.yield() }
        calls[0].cancel()
        await gate.open()

        await #expect(throws: CancellationError.self) { try await calls[0].value }
        for call in calls.dropFirst() {
            #expect(try await call.value == Answer(ok: true))
        }
        #expect(await h.transport.refreshCount == 1)
        #expect(await h.transport.apiRequests.count == 11)
        #expect(await h.transport.apiRequests.allSatisfy { $0.bearer == "Bearer access-2" })
    }

    @Test func rejectedTokenIsRefreshedAndRequestRepeatedOnce() async throws {
        let h = Harness { request in
            if request.isRefresh { return tokenReply(2) }
            return request.bearer == "Bearer access-1" ? reply(401) : okReply
        }
        let answer: Answer = try await h.api.post("v1/x", body: Answer(ok: true))
        #expect(answer == Answer(ok: true))
        let api = await h.transport.apiRequests
        #expect(api.map(\.bearer) == ["Bearer access-1", "Bearer access-2"])
        #expect(api[0].httpBody == api[1].httpBody)
        #expect(await h.transport.refreshCount == 1)
    }

    @Test func secondRejectionSurfaces() async throws {
        let h = Harness { request in request.isRefresh ? tokenReply(2) : reply(401) }
        await #expect(throws: APIError.unauthorized) {
            let _: Answer = try await h.api.get("v1/x")
        }
        #expect(await h.transport.apiRequests.count == 2)
        #expect(await h.transport.refreshCount == 1)
        #expect(try await h.auth.restore() == signedIn)
    }

    @Test func lateRejectionUsesTheNewTokenWithoutRefreshing() async throws {
        let h = Harness(handler: refreshing)
        let old = try await h.auth.accessToken()
        let first = try await h.auth.accessToken(afterRejectionOf: old)
        let second = try await h.auth.accessToken(afterRejectionOf: old)
        #expect([first.value, second.value] == ["access-2", "access-2"])
        #expect(await h.transport.refreshCount == 1)
    }

    @Test func rejectionFromAnEarlierSignInIsNotReplayed() async throws {
        let h = Harness { _ in tokenReply(2) }
        let old = try await h.auth.accessToken()
        try await h.auth.signIn(email: "a@b.test", password: "pw")
        await #expect(throws: APIError.signedOut) {
            try await h.auth.accessToken(afterRejectionOf: old)
        }
    }

    @Test(arguments: [400, 401, 403])
    func refusedRefreshSignsOut(status: Int) async throws {
        let h = Harness(stored: session(1, expiresIn: 0)) { _ in reply(status, #"{"error":"invalid_grant"}"#) }
        var states = await h.auth.authStates().makeAsyncIterator()
        #expect(await states.next() == signedIn)
        await #expect(throws: APIError.signedOut) {
            let _: Answer = try await h.api.get("v1/x")
        }
        #expect(await states.next() == .signedOut)
        #expect(try h.store.load() == nil)
        #expect(await h.transport.apiRequests.isEmpty)
    }

    @Test(arguments: [0, 429, 500, 503])
    func failedRefreshKeepsTheSession(status: Int) async throws {
        let h = Harness(stored: session(1, expiresIn: 0)) { _ in
            if status == 0 { throw URLError(.notConnectedToInternet) }
            return reply(status)
        }
        let expected: APIError =
            status == 0
            ? .network(code: URLError.Code.notConnectedToInternet.rawValue) : .server(status: status)
        await #expect(throws: expected) {
            let _: Answer = try await h.api.get("v1/x")
        }
        #expect(try await h.auth.restore() == signedIn)
        #expect(try h.store.load() == session(1, expiresIn: 0))
        await h.transport.setHandler(refreshing)
        let _: Answer = try await h.api.get("v1/x")
        #expect(try h.store.load()?.refreshToken == "refresh-2")
    }

    @Test func rotatedSessionIsSavedBeforeItIsUsed() async throws {
        let store = FailingStore(session(1, expiresIn: 0), failures: 2)
        let transport = StubTransport(refreshing)
        let auth = AuthClient(configuration: configuration, store: store, transport: transport, now: { startTime })
        let api = APIClient(configuration: configuration, auth: auth, transport: transport)
        for _ in 0..<2 {
            await #expect(throws: SessionStoreError.keychain(status: -1)) {
                let _: Answer = try await api.get("v1/x")
            }
        }
        #expect(await transport.apiRequests.isEmpty)
        #expect(await auth.lastStorageError == .keychain(status: -1))
        let _: Answer = try await api.get("v1/x")
        #expect(try store.inner.load()?.refreshToken == "refresh-2")
        #expect(await transport.refreshCount == 1)
    }

    @Test func signsOutOnThisDeviceOnly() async throws {
        let h = Harness { _ in reply(204) }
        let result = await h.auth.signOut()
        #expect(result.succeeded)
        let request = try #require(await h.transport.requests.first)
        #expect(request.url?.absoluteString == "https://project.example.test/auth/v1/logout?scope=local")
        #expect(request.httpMethod == "POST")
        #expect(request.bearer == "Bearer access-1")
        #expect(request.value(forHTTPHeaderField: "apikey") == "anon-placeholder")
        #expect(try h.store.load() == nil)
        #expect(try await h.auth.restore() == .signedOut)
    }

    @Test(arguments: [0, 401, 500])
    func signOutClearsLocallyWhenTheServerFails(status: Int) async throws {
        let h = Harness { _ in
            if status == 0 { throw URLError(.notConnectedToInternet) }
            return reply(status)
        }
        let result = await h.auth.signOut()
        #expect(result.serverError != nil)
        #expect(result.storageError == nil)
        #expect(try h.store.load() == nil)
        #expect(try await h.auth.restore() == .signedOut)
    }

    @Test func signOutReportsStorageFailure() async throws {
        let transport = StubTransport { _ in reply(204) }
        let auth = AuthClient(configuration: configuration, store: FailingStore(session()), transport: transport)
        let result = await auth.signOut()
        #expect(result.storageError == .keychain(status: -2))
        #expect(try await auth.restore() == .signedOut)
    }

    @Test(arguments: [false, true])
    func refreshFinishingAfterSignOutDoesNotRestoreTheSession(signInAgain: Bool) async throws {
        let gate = Gate()
        let h = Harness(stored: session(1, expiresIn: 0)) { request in
            if request.isRefresh {
                await gate.wait()
                return tokenReply(2)
            }
            return request.isSignIn ? tokenReply(3) : reply(204)
        }
        let call = Task { () async throws -> Answer in try await h.api.get("v1/x") }
        await gate.waitForArrival()
        await h.auth.signOut()
        if signInAgain { try await h.auth.signIn(email: "a@b.test", password: "pw") }
        await gate.open()

        await #expect(throws: APIError.signedOut) { try await call.value }
        #expect(try h.store.load()?.refreshToken == (signInAgain ? "refresh-3" : nil))
        #expect(try await h.auth.restore() == (signInAgain ? signedIn : .signedOut))
        #expect(await h.transport.apiRequests.isEmpty)
    }

    @Test func everyListenerGetsCurrentStateAndChanges() async throws {
        let h = Harness(stored: nil) { request in request.isSignIn ? tokenReply(1) : reply(204) }
        var first = await h.auth.authStates().makeAsyncIterator()
        #expect(await first.next() == .signedOut)
        try await h.auth.signIn(email: "a@b.test", password: "pw")
        var second = await h.auth.authStates().makeAsyncIterator()
        #expect(await first.next() == signedIn)
        #expect(await second.next() == signedIn)
        await h.auth.signOut()
        #expect(await first.next() == .signedOut)
        #expect(await second.next() == .signedOut)
    }

    @Test func tokensDoNotLeak() async throws {
        let h = Harness(stored: nil) { _ in tokenReply(1) }
        let state = try await h.auth.signIn(email: "a@b.test", password: "pw")
        let stored = try #require(try h.store.load())
        let token = try await h.auth.accessToken()
        let values: [Any] = [stored, Optional(stored) as Any, token, state, h.auth, h.store, h.api, APIError.unauthorized]
        var texts = ["\(UserDefaults.standard.dictionaryRepresentation())"]
        for value in values {
            var dumped = ""
            dump(value, to: &dumped)
            texts += [String(describing: value), String(reflecting: value), dumped]
        }
        for text in texts {
            #expect(!text.contains("access-1"))
            #expect(!text.contains("refresh-1"))
        }
    }
}
