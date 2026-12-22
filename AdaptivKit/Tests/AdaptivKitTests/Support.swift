import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

let configuration = AdaptivConfiguration(
    apiBaseURL: URL(string: "https://project.example.test/functions/v1/api")!,
    supabaseURL: URL(string: "https://project.example.test")!,
    anonKey: "anon-placeholder")

let startTime = Date(timeIntervalSince1970: 1_800_000_000)

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value = startTime

    var now: Date { lock.withLock { value } }
    func advance(_ seconds: TimeInterval) { lock.withLock { value += seconds } }
}

/// Holds callers until opened.
actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var arrivals: [CheckedContinuation<Void, Never>] = []
    private var arrived = false

    func wait() async {
        arrived = true
        arrivals.forEach { $0.resume() }
        arrivals = []
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    /// Returns once someone is waiting at the gate.
    func waitForArrival() async {
        if arrived { return }
        await withCheckedContinuation { arrivals.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

actor StubTransport: HTTPTransport {
    typealias Handler = @Sendable (URLRequest) async throws -> HTTPResponse

    private var handler: Handler
    private(set) var requests: [URLRequest] = []

    init(_ handler: @escaping Handler) {
        self.handler = handler
    }

    func setHandler(_ handler: @escaping Handler) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request)
        let handler = self.handler
        return try await handler(request)
    }

    var refreshCount: Int { requests.filter { $0.isRefresh }.count }
    var apiRequests: [URLRequest] { requests.filter { $0.url!.path.contains("/functions/v1/api") } }
}

extension URLRequest {
    var isRefresh: Bool { url?.query == "grant_type=refresh_token" }
    var isSignIn: Bool { url?.query == "grant_type=password" }
    var isLogout: Bool { url?.path.hasSuffix("/auth/v1/logout") == true }
    var bearer: String? { value(forHTTPHeaderField: "Authorization") }
}

func reply(_ status: Int, _ body: String = "") -> HTTPResponse {
    HTTPResponse(status: status, data: Data(body.utf8))
}

/// A token answer for generation `n`: "access-n" and "refresh-n".
func tokenReply(_ n: Int, expiresIn: Int = 3600, expiresAt: Int? = nil) -> HTTPResponse {
    let at = expiresAt.map { "\"expires_at\":\($0)," } ?? ""
    return reply(
        200,
        """
        {"access_token":"access-\(n)","refresh_token":"refresh-\(n)",\(at)"expires_in":\(expiresIn),
         "user":{"id":"user-1","email":"me@example.test"}}
        """)
}

func session(_ n: Int = 1, expiresIn: TimeInterval = 3600) -> AuthSession {
    AuthSession(
        accessToken: "access-\(n)", refreshToken: "refresh-\(n)",
        expiresAt: startTime.addingTimeInterval(expiresIn),
        userId: "user-1", email: "me@example.test")
}

struct Harness {
    let clock = TestClock()
    let store: InMemorySessionStore
    let transport: StubTransport
    let auth: AuthClient
    let api: APIClient

    init(stored: AuthSession? = session(), handler: @escaping StubTransport.Handler) {
        let clock = self.clock
        store = InMemorySessionStore(stored)
        transport = StubTransport(handler)
        auth = AuthClient(configuration: configuration, store: store, transport: transport, now: { clock.now })
        api = APIClient(configuration: configuration, auth: auth, transport: transport)
    }
}

struct Answer: Codable, Equatable, Sendable {
    let ok: Bool
}

let okReply = reply(200, #"{"ok":true}"#)
