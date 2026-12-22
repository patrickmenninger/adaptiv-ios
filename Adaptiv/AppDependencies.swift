import AdaptivKit
import Foundation

/// The composition root: the clients the app is built from.
/// The transport, the session store and the cache directory can be replaced (for UI tests).
struct AppDependencies: Sendable {
    let environment: AdaptivEnvironment
    let auth: AuthClient
    let api: APIClient
    let cache: ViewCache

    init(
        configuration: BundledConfiguration,
        transport: any HTTPTransport,
        sessionStore: any SessionStore,
        cacheDirectory: URL
    ) {
        environment = configuration.environment
        let auth = AuthClient(
            configuration: configuration.configuration, store: sessionStore, transport: transport)
        self.auth = auth
        api = APIClient(configuration: configuration.configuration, auth: auth, transport: transport)
        cache = ViewCache(
            directory: cacheDirectory,
            writingOptions: .completeFileProtectionUntilFirstUserAuthentication,
            prepareDirectory: { directory in
                var url = directory
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try url.setResourceValues(values)
            })
    }

    static func live() -> Result<AppDependencies, ConfigurationError> {
        AppConfiguration.load().map { configuration in
            AppDependencies(
                configuration: configuration,
                transport: URLSessionTransport(),
                // One Keychain item per environment, so dev and prod sessions never overwrite each other.
                sessionStore: KeychainSessionStore(
                    account: "supabase-\(configuration.environment.rawValue)"),
                cacheDirectory: URL.applicationSupportDirectory
                    .appending(path: "ViewCache", directoryHint: .isDirectory))
        }
    }
}
