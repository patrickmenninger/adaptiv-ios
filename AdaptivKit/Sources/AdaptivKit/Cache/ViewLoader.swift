import Foundation

/// What a screen holds for one view.
public struct ViewState<View: CacheableView>: Sendable, Equatable {
    public struct Content: Sendable, Equatable {
        public let value: View
        public let savedAt: Date
        /// The view's `today` is over, so it must not be presented as today.
        public let isFromAnotherDay: Bool
    }

    public private(set) var content: Content?
    /// The last load failed. With `content` it is a note beside the cached data.
    public private(set) var error: UserFacingError?
    public private(set) var isFetching = false

    public init() {}

    /// Nothing to show yet and no failure to report.
    public var isLoading: Bool { visibleContent == nil && error == nil }

    /// What a screen may show. A copy from an earlier day stays hidden while it is fetched again and
    /// comes back only if that fails (rule P37-1).
    public var visibleContent: Content? {
        guard let content, !content.isFromAnotherDay || error != nil else { return nil }
        return content
    }

    public mutating func apply(_ event: ViewEvent<View>) {
        switch event {
        case .cached(let cached):
            content = Content(
                value: cached.value, savedAt: cached.savedAt, isFromAnotherDay: cached.isFromAnotherDay)
        case .fetching:
            isFetching = true
            error = nil
        case .fetched(let value, let savedAt):
            content = Content(value: value, savedAt: savedAt, isFromAnotherDay: false)
            isFetching = false
            error = nil
        case .failed(let failure):
            isFetching = false
            error = failure
        case .cancelled:
            isFetching = false
        }
    }

    /// Forget everything, for another user.
    public mutating func reset() {
        self = ViewState()
    }
}

public enum ViewEvent<View: CacheableView>: Sendable, Equatable {
    case cached(CachedView<View>)
    case fetching
    case fetched(View, savedAt: Date)
    case failed(UserFacingError)
    /// Cancelled or overtaken by a sign-out: not an error.
    case cancelled
}

/// Loads a view: the cached copy first, then the server unless the copy is still fresh.
public struct ViewLoader<View: CacheableView>: Sendable {
    private let api: APIClient
    private let cache: ViewCache
    private let variant: ViewVariant<View>?
    private let now: @Sendable () -> Date

    /// - Parameter variant: Which of the view's answers is loaded, such as Recovery's range.
    public init(
        api: APIClient, cache: ViewCache, variant: ViewVariant<View>? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.api = api
        self.cache = cache
        self.variant = variant
        self.now = now
    }

    /// - Parameters:
    ///   - force: Fetch even if the cached copy is fresh (retry, pull to refresh).
    ///   - onCacheFailure: A fetched view could not be saved. The load itself still succeeds.
    public func load(
        userId: String,
        force: Bool = false,
        onCacheFailure: @Sendable (any Error) -> Void = { _ in },
        apply: @MainActor @Sendable (ViewEvent<View>) -> Void
    ) async {
        // Taken before the request, so an answer that arrives after a sign-out is not stored.
        let ticket = await cache.ticket(for: userId)
        if let ticket, let cached = await cache.read(View.self, variant: variant, ticket: ticket) {
            await apply(.cached(cached))
            if cached.isFresh && !force { return }
        }
        await apply(.fetching)
        do {
            let (value, data) = try await api.fetch(View.self, query: variant?.query ?? [])
            try Task.checkCancellation()
            if let ticket {
                guard await cache.isCurrent(ticket) else {
                    await apply(.cancelled)
                    return
                }
                do {
                    try await cache.store(data, as: View.self, variant: variant, ticket: ticket)
                } catch {
                    onCacheFailure(error)
                }
            }
            await apply(.fetched(value, savedAt: now()))
        } catch {
            if let failure = UserFacingError(error) {
                await apply(.failed(failure))
            } else {
                await apply(.cancelled)
            }
        }
    }
}
