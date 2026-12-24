import AdaptivKit
import Foundation
import Observation

/// Deletes notes of the coach. A delete is sent once: after a lost answer the notes are read again,
/// and `CoachMemoryDelete` decides.
@MainActor
@Observable
final class CoachMemoryDeleteModel {
    /// The note being deleted; no other can be until it is done.
    private(set) var deleting: UUID?
    /// Gone from the server, whatever an older copy still says.
    private(set) var gone: Set<UUID> = []
    private(set) var failures: [UUID: String] = [:]
    private(set) var showsDeleted = false

    /// - Returns: what to announce.
    func delete(_ id: UUID, api: APIClient, reload: @MainActor () async -> MemoryViewData?) async -> String? {
        guard deleting == nil else { return nil }
        deleting = id
        defer { deleting = nil }
        failures[id] = nil
        showsDeleted = false

        do throws(WriteFailure) {
            _ = try await api.deleteCoachMemory(id)
            gone.insert(id)
            showsDeleted = true
            _ = await reload()
            return CoachMemoryPage.deletedText
        } catch {
            var memory: MemoryViewData?
            if error.requiresReload { memory = await reload() }
            switch CoachMemoryDelete.outcome(of: error, note: id, memory: memory) {
            case .deleted:
                gone.insert(id)
                showsDeleted = true
                return CoachMemoryPage.deletedText
            case .gone:
                gone.insert(id)
                return nil
            case .failed(let message):
                failures[id] = message
                return message
            }
        }
    }
}
