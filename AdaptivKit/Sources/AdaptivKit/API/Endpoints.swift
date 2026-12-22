import Foundation

/// A `GET /v1/views/...` answer. The path of each view is written here and nowhere else.
///
/// Conforming does not allow a view to be written to the device: that needs `CacheableView`.
public protocol APIView: Decodable, Sendable {
    static var path: String { get }
}

extension HomeViewData: APIView {
    public static var path: String { "v1/views/home" }
}

extension SettingsViewData: APIView {
    public static var path: String { "v1/views/settings" }
}

extension APIClient {
    public func home() async throws -> HomeViewData {
        try await fetch(HomeViewData.self).value
    }

    public func settings() async throws -> SettingsViewData {
        try await fetch(SettingsViewData.self).value
    }
}
