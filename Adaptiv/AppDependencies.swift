import AdaptivKit
import Foundation

/// The composition root: the clients the app is built from.
/// The transport, the session store, the cache directory and the widget's file and clock can be
/// replaced (for UI tests).
struct AppDependencies: Sendable {
    let environment: AdaptivEnvironment
    let auth: AuthClient
    let api: APIClient
    let cache: ViewCache
    /// The only writer of what the widget shows.
    let widget: WidgetSnapshotKeeper
    /// The exported files on their way to the share sheet.
    let exports: ExportFiles
    /// The weigh-in reminder of this iPhone.
    let weighIn: WeighInKeeper
    /// The time the widget preview is drawn for.
    let widgetNow: @Sendable () -> Date
    /// The logs of running workouts: one instance in the app, shared with whatever else logs a set.
    let logs: SessionLogStore

    init(
        configuration: BundledConfiguration,
        transport: any HTTPTransport,
        sessionStore: any SessionStore,
        cacheDirectory: URL,
        logs: SessionLogStore,
        cacheClock: @escaping @Sendable () -> Date = { Date() },
        widgetStore: any WidgetSnapshotStore,
        weighIn: WeighInKeeper,
        widgetNow: @escaping @Sendable () -> Date = { Date() }
    ) {
        widget = WidgetSnapshotKeeper(store: widgetStore)
        exports = ExportFiles(parent: URL.temporaryDirectory, writingOptions: .completeFileProtection)
        self.widgetNow = widgetNow
        self.weighIn = weighIn
        environment = configuration.environment
        self.logs = logs
        let auth = AuthClient(
            configuration: configuration.configuration, store: sessionStore, transport: transport)
        self.auth = auth
        api = APIClient(configuration: configuration.configuration, auth: auth, transport: transport)
        cache = ViewCache(
            directory: cacheDirectory,
            now: cacheClock,
            writingOptions: .completeFileProtectionUntilFirstUserAuthentication,
            prepareDirectory: { directory in
                var url = directory
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try url.setResourceValues(values)
            })
    }

    /// Beside the view cache, not in it: signing out clears that, and a log is kept (A3-5).
    static let liveLogs = SessionLogStore(
        directory: URL.applicationSupportDirectory.appending(path: "SessionLogs", directoryHint: .isDirectory))

    static func live() -> Result<AppDependencies, ConfigurationError> {
        #if DEBUG
        // UI tests replace the server, the stored session and the cache. Not in Release builds.
        if let scenario = UITestMode.scenario {
            return UITestMode.dependencies(for: scenario)
        }
        #endif
        return AppConfiguration.load().map { configuration in
            AppDependencies(
                configuration: configuration,
                transport: URLSessionTransport(),
                // One Keychain item per environment, so dev and prod sessions never overwrite each other.
                sessionStore: KeychainSessionStore(
                    account: "supabase-\(configuration.environment.rawValue)"),
                cacheDirectory: URL.applicationSupportDirectory
                    .appending(path: "ViewCache", directoryHint: .isDirectory),
                logs: liveLogs,
                widgetStore: WidgetSnapshotFile.appGroup(),
                weighIn: WeighInKeeper(
                    notifications: SystemWeighInNotifications(), store: DefaultsWeighInStore()))
        }
    }
}
