import AdaptivKit
import Foundation
import Observation

/// The Garmin activities linked to the sessions of one History page. Only kept in memory.
@MainActor
@Observable
final class HistoryLinksModel {
    /// The sessions `links` was asked for.
    private(set) var sessionIDs: [UUID] = []
    private(set) var links: RemoteViewModel<HistoryGarminViewData>?

    func load(sessionIDs ids: [UUID], userId: String, api: APIClient) async {
        guard !ids.isEmpty else {
            sessionIDs = []
            links = nil
            return
        }
        if ids != sessionIDs || links == nil {
            sessionIDs = ids
            // The API takes up to 50 ids.
            links = RemoteViewModel<HistoryGarminViewData>(request: .historyGarmin(sessionIDs: Array(ids.prefix(50))))
        }
        await links?.load(userId: userId, api: api)
    }
}
