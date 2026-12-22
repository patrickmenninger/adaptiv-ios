#if DEBUG
import AdaptivKit
import Foundation
import os

/// The app as the UI tests run it: no network, its own Keychain item and cache directory.
///
/// Debug builds only. A UI test chooses a scenario through the launch environment; scripts/build-ipa.sh
/// fails if the name of that variable is found in a Release app.
enum UITestMode {
    enum Scenario: String, Sendable {
        case normal
        /// Supabase Auth refuses the password.
        case wrongPassword
        case authUnavailable
        case offline
        /// The first settings request fails with a 500, later ones succeed.
        case settingsFailsOnce
        /// Settings requests are never answered.
        case slowSettings
        /// Sign-in gives an expired token, and the refresh is refused.
        case refusedRefresh
        case storageError
        case configurationError
    }

    private static let environment = ProcessInfo.processInfo.environment

    /// Nil in a normal launch.
    static let scenario: Scenario? = environment["ADAPTIV_UITEST_SCENARIO"].map { name in
        guard let scenario = Scenario(rawValue: name) else { fatalError("Unknown UI-test scenario: \(name)") }
        return scenario
    }

    /// The recorded `settings.json`, handed over by the test.
    static let settingsBody = environment["ADAPTIV_UITEST_SETTINGS"].map { Data($0.utf8) }

    static let host = "api.example.test"

    private static let keychainAccount = "supabase-uitest"

    private static var cacheDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "ViewCache-uitest", directoryHint: .isDirectory)
    }

    /// Once per launch, however often the dependencies are built.
    private static let resetIfAsked: Void = {
        guard environment["ADAPTIV_UITEST_RESET"] == "1" else { return }
        do {
            try KeychainSessionStore(account: keychainAccount).clear()
            if FileManager.default.fileExists(atPath: cacheDirectory.path) {
                try FileManager.default.removeItem(at: cacheDirectory)
            }
        } catch {
            fatalError("UI-test reset failed: \(error)")
        }
    }()

    static func dependencies(for scenario: Scenario) -> Result<AppDependencies, ConfigurationError> {
        if scenario == .configurationError {
            return .failure(ConfigurationError(key: .apiURL, problem: .unresolved))
        }
        _ = resetIfAsked

        let configuration: BundledConfiguration
        do throws(ConfigurationError) {
            configuration = try BundledConfiguration(info: [
                "AdaptivEnvironment": "dev",
                "AdaptivAPIURL": "https://\(host)/functions/v1/api",
                "AdaptivSupabaseURL": "https://\(host)",
                "AdaptivSupabaseAnonKey": "ui-test-anon",
            ])
        } catch {
            return .failure(error)
        }

        let sessionStore: any SessionStore =
            scenario == .storageError
            ? UnreadableSessionStore() : KeychainSessionStore(account: keychainAccount)
        // An hour ahead makes a cached view stale, so that it is shown and then fetched again.
        let clockOffset: TimeInterval = environment["ADAPTIV_UITEST_STALE_CACHE"] == "1" ? 3600 : 0

        return .success(
            AppDependencies(
                configuration: configuration,
                // A long timeout, so that a request that is never answered stays in the loading state.
                transport: URLSessionTransport(timeout: 600, protocolClasses: [UITestURLProtocol.self]),
                sessionStore: sessionStore,
                cacheDirectory: cacheDirectory,
                cacheClock: { Date().addingTimeInterval(clockOffset) }))
    }
}

/// A Keychain that cannot be read.
private struct UnreadableSessionStore: SessionStore {
    func load() throws -> AuthSession? { throw SessionStoreError.keychain(status: -25308) }
    func save(_ session: AuthSession) throws { throw SessionStoreError.keychain(status: -25308) }
    func clear() throws {}
}

/// Answers every request of the mocked transport. Nothing is passed on to the network, and a request
/// that no scenario expects stops the app, which fails the test.
private final class UITestURLProtocol: URLProtocol {
    private static let settingsRequests = OSAllocatedUnfairLock(initialState: 0)

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func stopLoading() {}

    override func startLoading() {
        guard let scenario = UITestMode.scenario, let url = request.url, url.host() == UITestMode.host else {
            fatalError("UI-test mock: unexpected host in \(String(describing: request.url))")
        }
        if scenario == .offline {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }

        let method = request.httpMethod ?? "GET"
        let grantType = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "grant_type" }?.value

        switch (method, url.path(), grantType) {
        case ("POST", "/auth/v1/token", "password"):
            switch scenario {
            case .wrongPassword: respond(400)
            case .authUnavailable: respond(500)
            // A lifetime of zero: the first API call has to refresh.
            case .refusedRefresh: respond(200, body: Self.tokenBody(lifetime: 0))
            default: respond(200, body: Self.tokenBody(lifetime: 3600))
            }
        case ("POST", "/auth/v1/token", "refresh_token") where scenario == .refusedRefresh:
            respond(400)
        case ("POST", "/auth/v1/logout", _):
            respond(204)
        case ("GET", "/functions/v1/api/v1/views/settings", _):
            settings(scenario)
        default:
            fatalError("UI-test mock: unmatched request \(method) \(url.path())")
        }
    }

    private func settings(_ scenario: UITestMode.Scenario) {
        if scenario == .slowSettings { return }
        let number = Self.settingsRequests.withLock { count in
            count += 1
            return count
        }
        if scenario == .settingsFailsOnce && number == 1 {
            respond(500)
            return
        }
        guard let body = UITestMode.settingsBody else {
            fatalError("UI-test mock: the settings fixture was not passed in")
        }
        respond(200, body: body)
    }

    private func respond(_ status: Int, body: Data = Data("{}".utf8)) {
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"])
        else { fatalError("UI-test mock: no response could be made") }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// Fake tokens that look like nothing real.
    private static func tokenBody(lifetime: Int) -> Data {
        Data(
            """
            {"access_token":"access-1","refresh_token":"refresh-1","expires_in":\(lifetime),
            "user":{"id":"ui-test-user","email":"ui-test@adaptiv.test"}}
            """.utf8)
    }
}
#endif
