import AdaptivKit
import Observation

/// The page of a list that is on screen, only kept in memory. Every page has a model of its own, so a
/// failed load cannot show another page as this one, and a late answer for a page that was left goes
/// nowhere.
@MainActor
@Observable
final class PagedViewModel<Page: Decodable & Sendable> {
    /// Nil on the newest page.
    private(set) var cursor: String?
    private(set) var page: RemoteViewModel<Page>
    @ObservationIgnored private let request: @Sendable (String?) -> ViewRequest<Page>

    init(request: @escaping @Sendable (String?) -> ViewRequest<Page>) {
        self.request = request
        page = RemoteViewModel(request: request(nil))
    }

    func show(_ cursor: String?) {
        guard cursor != self.cursor else { return }
        self.cursor = cursor
        page = RemoteViewModel(request: request(cursor))
    }

    /// - Returns: the loaded page, or nil if it failed or is no longer the one on screen.
    func load(userId: String, api: APIClient) async -> Page? {
        let current = page
        let value = await current.load(userId: userId, api: api)
        return current === page ? value : nil
    }
}
