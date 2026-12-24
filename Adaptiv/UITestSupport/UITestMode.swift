#if DEBUG
import AdaptivKit
import Foundation
import os

/// The app as the UI tests run it: no network, its own Keychain item and cache directory.
///
/// Debug builds only. A UI test chooses a scenario through the launch environment and hands over the
/// recorded answers as files of its own bundle, which the simulator's apps can read. scripts/build-ipa.sh
/// fails if the names of those variables are found in a Release app.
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

    /// The directory holding the recorded answers.
    static let router = environment["ADAPTIV_UITEST_FIXTURES"].map {
        UITestRouter(fixtures: URL(filePath: $0, directoryHint: .isDirectory))
    }

    /// The test's changes, after those of the scenario.
    static let routes: [UITestRoute] = {
        var routes: [UITestRoute] = []
        if let text = environment["ADAPTIV_UITEST_ROUTES"] {
            do {
                routes = try JSONDecoder().decode([UITestRoute].self, from: Data(text.utf8))
            } catch {
                fatalError("Unreadable UI-test routes: \(error)")
            }
        }
        switch scenario {
        case .settingsFailsOnce: routes.append(UITestRoute("GET /v1/views/settings", status: 500, times: 1))
        case .slowSettings: routes.append(UITestRoute("GET /v1/views/settings", hang: true))
        default: break
        }
        return routes
    }()

    /// Where the writes the mock receives are appended, if the test asks for them.
    static let writesFile = environment["ADAPTIV_UITEST_WRITES"].map { URL(filePath: $0) }

    /// Where the notifications and activities are appended, if the test asks for them.
    private static let signalsFile = environment["ADAPTIV_UITEST_SIGNALS"].map { URL(filePath: $0) }
    private static let signalsLock = OSAllocatedUnfairLock(initialState: ())

    /// As if the athlete had refused notifications.
    static let alertsAreRefused = environment["ADAPTIV_UITEST_ALERTS_OFF"] == "1"

    /// Show the Live Activity's views instead of the app, for screenshots.
    static let showsActivityGallery = scenario != nil && environment["ADAPTIV_UITEST_GALLERY"] == "1"

    /// Show the design's shared parts instead of the app.
    static let showsDesign = scenario != nil && environment["ADAPTIV_UITEST_DESIGN"] == "1"

    /// Opens the screen the test asked for, once. Unknown names stop the app, which fails the test.
    @MainActor
    static func start(_ navigator: AppNavigator) {
        guard scenario != nil, !hasStarted, let name = environment["ADAPTIV_UITEST_START"] else { return }
        hasStarted = true
        let parts = name.split(separator: "/").map(String.init)
        let id = parts.last.flatMap(UUID.init(uuidString:))
        switch (parts[0], id) {
        case ("calendar", _): navigator.tab = .calendar
        case ("library", _): navigator.tab = .workouts
        case ("more", _): navigator.tab = .settings
        case ("goals", _): navigator.open(.goals)
        case ("recovery", _): navigator.open(.recovery)
        case ("history", _): navigator.open(.history)
        case ("activities", _): navigator.open(.activities)
        case ("exercises", _): navigator.open(.exercises)
        case ("records", _): navigator.open(.records)
        case ("workouts", _): navigator.open(.workouts)
        case ("coach", _): navigator.open(.coach)
        case ("settings", _): navigator.tab = .settings
        case ("settings-you", _): openSettings(navigator, .you)
        case ("settings-units", _): openSettings(navigator, .units)
        case ("settings-numbers", _): openSettings(navigator, .numbers)
        case ("settings-coach", _): openSettings(navigator, .coach)
        case ("settings-access", _): openSettings(navigator, .coachAccess)
        case ("settings-notifications", _): openSettings(navigator, .notifications)
        case ("settings-appearance", _): openSettings(navigator, .appearance)
        case ("settings-garmin", _): openSettings(navigator, .garmin)
        case ("weight", _): navigator.open(.weight)
        case ("widgets", _): navigator.open(.widgets)
        case ("integrations", _): navigator.open(.integrations)
        case ("export", _): navigator.open(.export)
        case ("usage", _): navigator.open(.usage)
        case ("new-goal", _): navigator.open(.newGoal)
        case ("new-template", _): navigator.open(.newTemplateType(type(parts)))
        case ("new-workout", _): navigator.open(.newWorkoutType(type(parts), nil))
        case ("workout", let id?): navigator.open(.workout(id))
        case ("session", let id?): navigator.open(.session(id))
        case ("activity", let id?): navigator.open(.activity(id))
        case ("exercise", let id?): navigator.open(.exercise(id))
        case ("template", let id?): navigator.open(.template(id))
        case ("goal", let id?): navigator.open(.goal(id))
        case ("report", let id?): navigator.open(.coachReport(id))
        case ("proposal", let id?): navigator.open(.coachProposal(id))
        default: fatalError("Unknown UI-test screen: \(name)")
        }
    }

    /// On the Settings tab, as a tap on its menu would.
    @MainActor
    private static func openSettings(_ navigator: AppNavigator, _ page: SettingsPage) {
        navigator.tab = .settings
        navigator.open(.settingsPage(page))
    }

    @MainActor private static var hasStarted = false

    private static func type(_ parts: [String]) -> PlanType {
        guard parts.count == 2, let type = PlanType(rawValue: parts[1]) else {
            fatalError("Unknown workout type in the UI-test screen: \(parts)")
        }
        return type
    }

    /// Signed in from the start, without typing: a session that looks like nothing real.
    private static func storeSession() throws {
        let session = """
            {"accessToken":"access-1","refreshToken":"refresh-1","userId":"ui-test-user",\
            "email":"ui-test@adaptiv.test","expiresAt":\(Date().addingTimeInterval(3600).timeIntervalSinceReferenceDate)}
            """
        try KeychainSessionStore(account: keychainAccount)
            .save(JSONDecoder().decode(AuthSession.self, from: Data(session.utf8)))
    }

    static func record(_ signal: UITestSignal) {
        guard let file = signalsFile else { return }
        signalsLock.withLock { _ in
            do {
                var lines = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : Data()
                lines.append(try JSONEncoder().encode(signal))
                lines.append(0x0a)
                try lines.write(to: file, options: .atomic)
            } catch {
                fatalError("UI-test mock: the signal could not be recorded: \(error)")
            }
        }
    }

    static let host = "api.example.test"

    private static let keychainAccount = "supabase-uitest"

    private static var cacheDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "ViewCache-uitest", directoryHint: .isDirectory)
    }

    /// The simulator's build may have no App Group, so the widget's file is the app's own.
    private static var widgetDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Widget-uitest", directoryHint: .isDirectory)
    }

    /// Noon of the third day of the recorded week, so that the preview shows it on whatever day the
    /// tests run.
    private static func widgetClock() -> @Sendable () -> Date {
        guard let router else { return { Date() } }
        do {
            let week = try JSONDecoder().decode(WeekSummaryViewData.self, from: router.fixture("week-summary"))
            let day = try CalendarMath.addDays(week.weekStart, 2)
            guard let noon = Instant("\(day)T12:00:00Z")?.date else { fatalError("UI-test mock: no widget time") }
            return { noon }
        } catch {
            fatalError("UI-test mock: the recorded week cannot be read: \(error)")
        }
    }

    private static var logDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "SessionLogs-uitest", directoryHint: .isDirectory)
    }

    private static let logs = SessionLogStore(directory: logDirectory)

    /// Once per launch, however often the dependencies are built.
    private static let resetIfAsked: Void = {
        guard environment["ADAPTIV_UITEST_RESET"] == "1" else { return }
        UserDefaults.standard.removeObject(forKey: KeyNoticeDismissal.defaultsKey)
        UserDefaults.standard.removeObject(forKey: ThemeChoice.defaultsKey)
        do {
            try KeychainSessionStore(account: keychainAccount).clear()
            for directory in [cacheDirectory, widgetDirectory, logDirectory]
            where FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.removeItem(at: directory)
            }
            if environment["ADAPTIV_UITEST_SIGNED_IN"] == "1" { try storeSession() }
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
                logs: logs,
                cacheClock: { Date().addingTimeInterval(clockOffset) },
                widgetStore: WidgetSnapshotFile(directory: widgetDirectory),
                weighIn: UITestWeighIn.keeper(),
                widgetNow: widgetClock()))
    }
}

/// A Keychain that cannot be read.
private struct UnreadableSessionStore: SessionStore {
    func load() throws -> AuthSession? { throw SessionStoreError.keychain(status: -25308) }
    func save(_ session: AuthSession) throws { throw SessionStoreError.keychain(status: -25308) }
    func clear() throws {}
}

/// Answers every request of the mocked transport. Nothing is passed on to the network, and a request
/// that nothing expects stops the app, which fails the test.
private final class UITestURLProtocol: URLProtocol {
    private static let apiPrefix = "/functions/v1/api/"
    /// How often each of `UITestMode.routes` has answered.
    private static let used = OSAllocatedUnfairLock(initialState: [Int: Int]())
    private static let writeLock = OSAllocatedUnfairLock(initialState: ())

    private let isStopped = OSAllocatedUnfairLock(initialState: false)

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func stopLoading() {
        isStopped.withLock { $0 = true }
    }

    override func startLoading() {
        guard let scenario = UITestMode.scenario, let url = request.url, url.host() == UITestMode.host else {
            fatalError("UI-test mock: unexpected host in \(String(describing: request.url))")
        }
        if scenario == .offline {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }

        let method = request.httpMethod ?? "GET"
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let query = Dictionary(
            (parts?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })

        switch (method, url.path(), query["grant_type"]) {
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
        default:
            guard url.path().hasPrefix(Self.apiPrefix) else {
                fatalError("UI-test mock: unmatched request \(method) \(url.path())")
            }
            api(method: method, path: String(url.path().dropFirst(Self.apiPrefix.count)), query: query)
        }
    }

    private func api(method: String, path: String, query: [String: String]) {
        guard let router = UITestMode.router else {
            fatalError("UI-test mock: the fixtures were not passed in")
        }
        let segments = path.split(separator: "/").map(String.init)
        let body = requestBody()
        if method == "POST" { Self.record(UITestWrite(method: method, path: "/\(path)", body: body)) }

        let change = Self.change(method: method, path: segments)
        if change?.hang == true { return }

        var answer: UITestRouter.Answer
        if let change, change.status != nil || change.fixture != nil || change.body != nil {
            let data =
                change.fixture.map { router.fixture($0) } ?? change.body.map { Data($0.utf8) } ?? Data("{}".utf8)
            answer = UITestRouter.Answer(status: change.status ?? 200, body: data)
        } else if let usual = router.answer(method: method, path: segments, query: query, body: Data(body.utf8)) {
            answer = usual
        } else {
            fatalError("UI-test mock: unmatched request \(method) /\(path)")
        }

        // As the server: what was saved on a session is what is read afterwards.
        if answer.status == 200 {
            answer.body = Self.remember(method: method, path: segments, body: body, answer: answer.body)
        }
        let sent = answer

        guard let delay = change?.delaySeconds else {
            respond(sent.status, body: sent.body, headers: sent.headers)
            return
        }
        // The loading system allows an answer from any thread; a stopped request gets none.
        nonisolated(unsafe) let loading = self
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) {
            if loading.isStopped.withLock({ $0 }) { return }
            loading.respond(sent.status, body: sent.body, headers: sent.headers)
        }
    }

    /// The notes and results saved on each session, as JSON.
    private static let savedOnSessions = OSAllocatedUnfairLock(initialState: [String: [String: Data]]())

    private static func remember(method: String, path: [String], body: String, answer: Data) -> Data {
        if method == "POST", path.count == 4, path[1] == "sessions", path[3] == "notes" || path[3] == "cardio-results" {
            let saved = Data(body.utf8)
            savedOnSessions.withLock { $0[path[2].lowercased(), default: [:]][path[3]] = saved }
            return answer
        }
        guard method == "GET", path.count == 4, path[1] == "views", path[2] == "sessions",
            let saved = savedOnSessions.withLock({ $0[path[3].lowercased()] })
        else { return answer }
        do {
            guard var view = try JSONSerialization.jsonObject(with: answer) as? [String: Any] else { return answer }
            if let notes = saved["notes"],
                let fields = try JSONSerialization.jsonObject(with: notes) as? [String: Any]
            {
                var session = view["session"] as? [String: Any] ?? [:]
                session.merge(fields) { _, new in new }
                view["session"] = session
            }
            if let results = saved["cardio-results"] {
                view["results"] = try JSONSerialization.jsonObject(with: results)
            }
            return try JSONSerialization.data(withJSONObject: view)
        } catch {
            fatalError("UI-test mock: a saved session could not be read back: \(error)")
        }
    }

    /// The first of the changes for this route that is not used up, which this counts as used.
    private static func change(method: String, path: [String]) -> UITestRoute? {
        used.withLock { used in
            for (index, route) in UITestMode.routes.enumerated()
            where UITestRouter.matches(route.route, method: method, path: path) {
                let count = used[index, default: 0]
                if let times = route.times, count >= times { continue }
                used[index] = count + 1
                return route
            }
            return nil
        }
    }

    /// The loading system hands a body over as a stream.
    private func requestBody() -> String {
        if let data = request.httpBody { return String(decoding: data, as: UTF8.self) }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else { fatalError("UI-test mock: the request body cannot be read") }
            if count == 0 { break }
            data.append(contentsOf: buffer[0..<count])
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func record(_ write: UITestWrite) {
        guard let file = UITestMode.writesFile else { return }
        writeLock.withLock { _ in
            do {
                var lines = FileManager.default.fileExists(atPath: file.path) ? try Data(contentsOf: file) : Data()
                lines.append(try JSONEncoder().encode(write))
                lines.append(0x0a)
                try lines.write(to: file, options: .atomic)
            } catch {
                fatalError("UI-test mock: the write could not be recorded: \(error)")
            }
        }
    }

    private func respond(_ status: Int, body: Data = Data("{}".utf8), headers: [String: String] = [:]) {
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"].merging(headers) { _, new in new })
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
