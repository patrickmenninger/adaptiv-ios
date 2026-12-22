import Foundation

/// Which backend a build talks to.
public enum AdaptivEnvironment: String, Sendable {
    case dev
    case prod
}

/// Names the bad Info.plist key. Never carries the value.
public struct ConfigurationError: Error, Equatable, Sendable, LocalizedError, CustomStringConvertible {
    public enum Key: String, Sendable, CaseIterable {
        case environment = "AdaptivEnvironment"
        case apiURL = "AdaptivAPIURL"
        case supabaseURL = "AdaptivSupabaseURL"
        case anonKey = "AdaptivSupabaseAnonKey"
    }

    public enum Problem: Equatable, Sendable {
        case missing
        /// A build setting was not substituted, so `$(...)` is still there.
        case unresolved
        case invalid
    }

    public let key: Key
    public let problem: Problem

    public init(key: Key, problem: Problem) {
        self.key = key
        self.problem = problem
    }

    public var description: String {
        let reason =
            switch problem {
            case .missing: "is missing"
            case .unresolved: "was not filled in by the build"
            case .invalid: "is not valid"
            }
        return "Configuration value \(key.rawValue) \(reason)."
    }

    public var errorDescription: String? { description }
}

/// The configuration that the build put into Info.plist (written by `scripts/make-config.mjs`).
public struct BundledConfiguration: Sendable {
    public let environment: AdaptivEnvironment
    public let configuration: AdaptivConfiguration

    public init(info: [String: Any]) throws(ConfigurationError) {
        let environmentText = try Self.value(.environment, in: info)
        guard let environment = AdaptivEnvironment(rawValue: environmentText) else {
            throw ConfigurationError(key: .environment, problem: .invalid)
        }

        let apiURL = try Self.url(.apiURL, in: info)
        guard !apiURL.absoluteString.hasSuffix("/") else {
            throw ConfigurationError(key: .apiURL, problem: .invalid)
        }

        let supabaseURL = try Self.url(.supabaseURL, in: info)
        guard supabaseURL.path.isEmpty else {
            throw ConfigurationError(key: .supabaseURL, problem: .invalid)
        }

        let anonKey = try Self.value(.anonKey, in: info)

        self.environment = environment
        self.configuration = AdaptivConfiguration(apiBaseURL: apiURL, supabaseURL: supabaseURL, anonKey: anonKey)
    }

    private static func value(
        _ key: ConfigurationError.Key, in info: [String: Any]
    ) throws(ConfigurationError) -> String {
        guard let text = info[key.rawValue] as? String, !text.isEmpty else {
            throw ConfigurationError(key: key, problem: .missing)
        }
        guard !text.contains("$(") else {
            throw ConfigurationError(key: key, problem: .unresolved)
        }
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw ConfigurationError(key: key, problem: .invalid)
        }
        return text
    }

    private static func url(
        _ key: ConfigurationError.Key, in info: [String: Any]
    ) throws(ConfigurationError) -> URL {
        let text = try value(key, in: info)
        guard let parts = URLComponents(string: text),
            parts.scheme == "https",
            let host = parts.host, !host.isEmpty,
            parts.user == nil, parts.password == nil,
            parts.query == nil, parts.fragment == nil,
            let url = parts.url
        else {
            throw ConfigurationError(key: key, problem: .invalid)
        }
        return url
    }
}
