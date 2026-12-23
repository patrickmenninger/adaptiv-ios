import Foundation

public enum WidgetStoreError: Error, Sendable, Equatable {
    /// This install has no App Group, so the app and the widget share nothing.
    case noContainer
    case notRead, notWritten, notDeleted
}

/// The file the snapshot is kept in.
public protocol WidgetSnapshotStore: Sendable {
    /// Nil if there is none.
    func read() throws -> Data?
    func write(_ data: Data) throws
    /// True if there was one.
    func delete() throws -> Bool
}

/// The only writer of the widget's snapshot. It deletes it at sign-out and for another user, and
/// refuses the answers of requests that began before that or before a newer one that was saved.
public actor WidgetSnapshotKeeper {
    /// Proof that a request started while a user was signed in, and in which order.
    public struct Ticket: Sendable, Equatable {
        let generation: Int
        let number: Int
    }

    public enum SaveResult: Sendable, Equatable {
        case saved, unchanged
        /// The request is too old to be taken.
        case stale
    }

    private let store: any WidgetSnapshotStore
    private var userId: String?
    private var generation = 0
    private var issued = 0
    private var newestSaved = 0
    /// A delete failed and has to be tried again.
    private var isDeletePending = false

    public init(store: any WidgetSnapshotStore) {
        self.store = store
    }

    /// Call for every auth state, the first one included.
    /// - Returns: true if a snapshot was deleted, so that the widget must be reloaded.
    public func follow(_ state: AuthState) throws -> Bool {
        switch state {
        case .signedOut:
            userId = nil
            generation += 1
            return try delete()
        case .signedIn(let newUserId, _):
            guard newUserId != userId else { return false }
            // At launch the saved snapshot is this user's: every sign-out deletes it.
            let isAnotherUser = userId != nil
            userId = newUserId
            generation += 1
            return isAnotherUser || isDeletePending ? try delete() : false
        }
    }

    /// Nil unless `userId` is the signed-in user. Taken before the request.
    public func ticket(for userId: String) -> Ticket? {
        guard userId == self.userId else { return nil }
        issued += 1
        return Ticket(generation: generation, number: issued)
    }

    /// The saved snapshot; nil if there is none or it cannot be understood.
    public func stored(_ ticket: Ticket) throws -> WidgetSnapshot? {
        guard ticket.generation == generation else { return nil }
        return try store.read().flatMap(WidgetSnapshot.decode)
    }

    public func save(_ snapshot: WidgetSnapshot, ticket: Ticket) throws -> SaveResult {
        guard ticket.generation == generation, ticket.number >= newestSaved else { return .stale }
        newestSaved = ticket.number
        // A file that cannot be read is written again.
        if let data = try? store.read(), WidgetSnapshot.decode(data) == snapshot { return .unchanged }
        try store.write(snapshot.encoded())
        isDeletePending = false
        return .saved
    }

    private func delete() throws -> Bool {
        do {
            let existed = try store.delete()
            isDeletePending = false
            return existed
        } catch WidgetStoreError.noContainer {
            // Nothing can have been saved.
            return false
        } catch {
            isDeletePending = true
            throw error
        }
    }
}
