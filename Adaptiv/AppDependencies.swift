import AdaptivKit

/// The composition root: the clients the app is built from.
/// The transport and the session store can be replaced (for UI tests).
struct AppDependencies: Sendable {
    let environment: AdaptivEnvironment
    let auth: AuthClient
    let api: APIClient

    init(
        configuration: BundledConfiguration,
        transport: any HTTPTransport,
        sessionStore: any SessionStore
    ) {
        environment = configuration.environment
        let auth = AuthClient(
            configuration: configuration.configuration, store: sessionStore, transport: transport)
        self.auth = auth
        api = APIClient(configuration: configuration.configuration, auth: auth, transport: transport)
    }

    static func live() -> Result<AppDependencies, ConfigurationError> {
        AppConfiguration.load().map { configuration in
            AppDependencies(
                configuration: configuration,
                transport: URLSessionTransport(),
                // One Keychain item per environment, so dev and prod sessions never overwrite each other.
                sessionStore: KeychainSessionStore(
                    account: "supabase-\(configuration.environment.rawValue)"))
        }
    }
}
