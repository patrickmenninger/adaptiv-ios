import Foundation
import Testing

@testable import AdaptivKit

private final class MemoryStore: WidgetSnapshotStore, @unchecked Sendable {
    private let lock = NSLock()
    private var data: Data?
    private var writes = 0
    private var failure: WidgetStoreError?

    var contents: Data? { lock.withLock { data } }
    var writeCount: Int { lock.withLock { writes } }
    func fail(_ error: WidgetStoreError?) { lock.withLock { failure = error } }
    func put(_ value: Data) { lock.withLock { data = value } }

    func read() throws -> Data? {
        try lock.withLock {
            if let failure { throw failure }
            return data
        }
    }

    func write(_ value: Data) throws {
        try lock.withLock {
            if let failure { throw failure }
            data = value
            writes += 1
        }
    }

    func delete() throws -> Bool {
        try lock.withLock {
            if let failure { throw failure }
            defer { data = nil }
            return data != nil
        }
    }
}

private func snapshot(_ zone: String = "UTC") throws -> WidgetSnapshot {
    WidgetSnapshot(week: try decodeFixture(WeekSummaryViewData.self, "week-summary"), timezone: zone)
}

private let userA = AuthState.signedIn(userId: "a", email: "a@adaptiv.test")
private let userB = AuthState.signedIn(userId: "b", email: "b@adaptiv.test")

@Suite struct WidgetSnapshotKeeperTests {
    private let store = MemoryStore()
    private var keeper: WidgetSnapshotKeeper { WidgetSnapshotKeeper(store: store) }

    @Test func savesOnlyWhatChanged() async throws {
        let keeper = keeper
        _ = try await keeper.follow(userA)
        let first = try #require(await keeper.ticket(for: "a"))
        #expect(try await keeper.save(try snapshot(), ticket: first) == .saved)
        let second = try #require(await keeper.ticket(for: "a"))
        #expect(try await keeper.save(try snapshot(), ticket: second) == .unchanged)
        #expect(try await keeper.save(try snapshot("Europe/London"), ticket: second) == .saved)
        #expect(store.writeCount == 2)
        #expect(try await keeper.stored(second) == (try snapshot("Europe/London")))
    }

    @Test func nothingIsWrittenAfterSignOut() async throws {
        let keeper = keeper
        _ = try await keeper.follow(userA)
        let early = try #require(await keeper.ticket(for: "a"))
        let inFlight = try #require(await keeper.ticket(for: "a"))
        #expect(try await keeper.save(try snapshot(), ticket: early) == .saved)
        #expect(try await keeper.follow(.signedOut))
        #expect(store.contents == nil)
        #expect(try await keeper.save(try snapshot(), ticket: inFlight) == .stale)
        #expect(store.contents == nil)
        #expect(await keeper.ticket(for: "a") == nil)
        // The same user again: the old request stays refused.
        _ = try await keeper.follow(userA)
        #expect(try await keeper.save(try snapshot(), ticket: inFlight) == .stale)
    }

    @Test func anotherUserDeletesAndRefusesTheFirstOnesAnswers() async throws {
        let keeper = keeper
        _ = try await keeper.follow(userA)
        let ticket = try #require(await keeper.ticket(for: "a"))
        _ = try await keeper.save(try snapshot(), ticket: ticket)
        #expect(try await keeper.follow(userB))
        #expect(store.contents == nil)
        #expect(try await keeper.save(try snapshot(), ticket: ticket) == .stale)
    }

    @Test func aLaunchSignedInKeepsAndSignedOutDeletes() async throws {
        let keeper = keeper
        store.put(try snapshot().encoded())
        #expect(try await keeper.follow(userA) == false)
        #expect(store.contents != nil)
        #expect(try await keeper.follow(.signedOut))
        #expect(store.contents == nil)
    }

    @Test func anOlderRequestDoesNotOverwriteANewerOne() async throws {
        let keeper = keeper
        _ = try await keeper.follow(userA)
        let older = try #require(await keeper.ticket(for: "a"))
        let newer = try #require(await keeper.ticket(for: "a"))
        #expect(try await keeper.save(try snapshot("Europe/London"), ticket: newer) == .saved)
        #expect(try await keeper.save(try snapshot(), ticket: older) == .stale)
        #expect(try await keeper.stored(newer)?.timezone == "Europe/London")
    }

    @Test func aFailedDeleteIsReportedAndTriedAgain() async throws {
        let keeper = keeper
        _ = try await keeper.follow(userA)
        store.put(try snapshot().encoded())
        store.fail(.notDeleted)
        await #expect(throws: WidgetStoreError.notDeleted) { try await keeper.follow(.signedOut) }
        store.fail(nil)
        #expect(try await keeper.follow(userB))
        #expect(store.contents == nil)
    }

    @Test func noAppGroupIsNoErrorToClearButOneToSave() async throws {
        let keeper = keeper
        store.fail(.noContainer)
        #expect(try await keeper.follow(.signedOut) == false)
        _ = try await keeper.follow(userA)
        let ticket = try #require(await keeper.ticket(for: "a"))
        await #expect(throws: WidgetStoreError.noContainer) {
            try await keeper.save(try snapshot(), ticket: ticket)
        }
    }

    @Test func anUnreadableFileIsReplaced() async throws {
        let keeper = keeper
        store.put(Data("not json".utf8))
        _ = try await keeper.follow(userA)
        let ticket = try #require(await keeper.ticket(for: "a"))
        #expect(try await keeper.stored(ticket) == nil)
        #expect(try await keeper.save(try snapshot(), ticket: ticket) == .saved)
    }
}
