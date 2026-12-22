import Foundation

/// The public values the app is built with. The caller supplies them; nothing here is a secret.
public struct AdaptivConfiguration: Sendable {
    /// Includes the function path, for example `https://<ref>.supabase.co/functions/v1/api`.
    public let apiBaseURL: URL
    public let supabaseURL: URL
    public let anonKey: String

    public init(apiBaseURL: URL, supabaseURL: URL, anonKey: String) {
        self.apiBaseURL = apiBaseURL
        self.supabaseURL = supabaseURL
        self.anonKey = anonKey
    }
}
