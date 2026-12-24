import Foundation
import Testing

@testable import AdaptivKit

struct SessionLogStoreTests {
    private let now = moment("2026-11-03T12:00:00Z")
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("adaptiv-logs-\(UUID().uuidString)", isDirectory: true)

    private var store: SessionLogStore { SessionLogStore(directory: directory) }

    private func log(_ session: Int = 1, blocks: [LogBlock] = []) -> SessionLog {
        SessionLog(sessionId: u(session), savedAt: Instant(now), blocks: blocks)
    }

    private func file(_ session: Int = 1) -> URL { directory.appendingPathComponent("\(u(session).wire).json") }

    private func put(_ text: String, session: Int = 1) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file(session))
    }

    private func clean() { try? FileManager.default.removeItem(at: directory) }

    @Test func roundTripsThroughAnotherInstance() throws {
        defer { clean() }
        #expect(try store.read(u(1)) == .none)
        var value = log(blocks: [logBlock(1, [logRow(11, logged: true)])])
        value.startedHere = true
        try store.write(value, now: now)
        #expect(try store.read(u(1)) == .log(value))
        #expect(try store.read(u(2)) == .none)
    }

    @Test func stampsTheSaveTimeAndKeepsOldLogs() throws {
        defer { clean() }
        let longAgo = now.addingTimeInterval(-90 * 86400)
        try store.write(log(), now: longAgo)
        guard case .log(let found) = try store.read(u(1)) else {
            Issue.record("No log")
            return
        }
        #expect(found.savedAt == Instant(logging: longAgo))
    }

    private func expectMovedAside(_ content: String, _ reason: SessionLogStore.Unreadable) throws {
        defer { clean() }
        try put(content)
        let shared = store
        guard case .unreadable(let found, let moved) = try shared.read(u(1)) else {
            Issue.record("Not reported")
            return
        }
        #expect(found == reason)
        #expect(!FileManager.default.fileExists(atPath: file().path))
        #expect(try Data(contentsOf: moved) == Data(content.utf8))
        // Still reported, also after a restart, until a new log is written.
        #expect(try store.read(u(1)) == .unreadable(reason, movedTo: moved))
        try shared.write(log(), now: now)
        #expect(try shared.read(u(1)) == .log(log()))
        #expect(try Data(contentsOf: moved) == Data(content.utf8))
    }

    @Test func movesACorruptFileAside() throws {
        try expectMovedAside("{ not json", .corrupt)
    }

    @Test func movesAnotherVersionAside() throws {
        try expectMovedAside(#"{"v":2,"sessionId":"\#(u(1).wire)"}"#, .otherVersion)
    }

    @Test func movesAnotherSessionsLogAside() throws {
        let other = try #require(String(data: JSONEncoder().encode(log(2)), encoding: .utf8))
        try expectMovedAside(other, .otherSession)
    }

    @Test func aWriteNeverOverwritesAnUnreadableFile() throws {
        defer { clean() }
        try put("damaged")
        try store.write(log(), now: now)
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(names.filter { $0.contains(".unreadable-") }.count == 1)
        #expect(try store.read(u(1)) == .log(log()))
    }

    @Test func createsOnlyOnceAndReportsAnUnreadableFileFirst() throws {
        defer { clean() }
        let shared = store
        try put("damaged")
        var made = 0
        func make() -> SessionLog {
            made += 1
            return log()
        }
        guard case .unreadable = try shared.loadOrCreate(u(1), now: now, make: make) else {
            Issue.record("Not reported")
            return
        }
        #expect(made == 0)
        #expect(try shared.loadOrCreate(u(1), now: now, make: make) == .log(log()))
        #expect(try shared.loadOrCreate(u(1), now: now, make: make) == .log(log()))
        #expect(made == 1)
    }

    @Test func endRemovesTheLogAndIgnoresLateWrites() throws {
        defer { clean() }
        let shared = store
        try shared.markStartedHere(u(1))
        try shared.write(log(), now: now)
        #expect(shared.wasStartedHere(u(1)))
        try shared.end(u(1))
        #expect(!FileManager.default.fileExists(atPath: file().path))
        #expect(!shared.wasStartedHere(u(1)))
        try shared.write(log(), now: now)
        try shared.markStartedHere(u(1))
        #expect(try shared.update(u(1), now: now) { $0.startedHere = true } == nil)
        #expect(try shared.loadOrCreate(u(1), now: now, make: { log() }) == nil)
        #expect(try shared.read(u(1)) == .none)
        #expect(!FileManager.default.fileExists(atPath: file().path))
        #expect(!shared.wasStartedHere(u(1)))
    }

    @Test func updateNeedsALogAndWritesOnlyChanges() throws {
        defer { clean() }
        let shared = store
        #expect(try shared.update(u(1), now: now) { $0.startedHere = true } == nil)
        #expect(try shared.read(u(1)) == .none)
        try shared.write(log(), now: now)
        let later = now.addingTimeInterval(60)
        try shared.update(u(1), now: later) { _ in }
        #expect(try shared.read(u(1)) == .log(log()))
        try shared.update(u(1), now: later) { $0.startedHere = true }
        guard case .log(let found) = try shared.read(u(1)) else {
            Issue.record("No log")
            return
        }
        #expect(found.startedHere && found.savedAt == Instant(later))
    }

    @Test func updatesFromManyTasksLoseNothing() async throws {
        defer { clean() }
        let shared = store
        try shared.write(log(blocks: [logBlock(1)]), now: now)
        let time = now
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<40 {
                group.addTask {
                    try shared.update(u(1), now: time) { $0.addRow(u(1), LogRow(key: u(100 + index))) }
                }
            }
            try await group.waitForAll()
        }
        guard case .log(let found) = try shared.read(u(1)) else {
            Issue.record("No log")
            return
        }
        #expect(Set(found.blocks[0].rows.map(\.key)) == Set((0..<40).map { u(100 + $0) }))
    }
}
