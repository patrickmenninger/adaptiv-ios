import Foundation

/// The addresses the Live Activity opens the app with: `adaptiv://session/<uuid>`. A widget's URL reaches
/// its own app without a registered scheme.
public enum AppLink: Sendable, Equatable {
    case session(UUID)

    private static let scheme = "adaptiv"
    private static let sessionHost = "session"

    /// Nil for anything that is not exactly an address made here.
    public init?(_ url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.scheme == Self.scheme,
            parts.host == Self.sessionHost, parts.user == nil, parts.password == nil, parts.port == nil,
            parts.query == nil, parts.fragment == nil, parts.path.hasPrefix("/"),
            let id = UUID(uuidString: String(parts.path.dropFirst()))
        else { return nil }
        self = .session(id)
    }

    public var url: URL? {
        switch self {
        case .session(let id): URL(string: "\(Self.scheme)://\(Self.sessionHost)/\(id.wire)")
        }
    }
}
