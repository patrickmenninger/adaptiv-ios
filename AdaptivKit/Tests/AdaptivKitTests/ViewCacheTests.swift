import Foundation
import Testing

@testable import AdaptivKit

/// A cache in its own temporary directory.
private struct CacheFixture {
    let clock = TestClock()
    let directory: URL
    let cache: ViewCache

    init() {
        let clock = self.clock
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("adaptiv-cache-\(UUID().uuidString)", isDirectory: true)
        cache = ViewCache(directory: directory, now: { clock.now })
    }

    func signIn(_ userId: String = "user-1") async throws -> CacheTicket {
        try await cache.follow(.signedIn(userId: userId, email: "me@example.test"))
        return try #require(await cache.ticket(for: userId))
    }

    /// The files below the cache directory, relative to it.
    var files: [String] {
        (FileManager.default.enumerator(atPath: directory.path)?.compactMap { $0 as? String } ?? [])
            .map { $0.replacingOccurrences(of: "\\", with: "/") }
            .filter { $0.hasSuffix(".json") }
            .sorted()
    }

    func onlyFile() throws -> URL {
        directory.appendingPathComponent(try #require(files.first))
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Noon in New York on 2026-12-22, the recorded Home's `today`.
private let recordedNoon = Instant("2026-12-22T17:00:00Z")!.date

private func setClock(_ clock: TestClock, to date: Date) {
    clock.advance(date.timeIntervalSince(clock.now))
}

@Suite struct ViewCacheTests {
    @Test func outdatedCopyIsKeptButNotFresh() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.markOutdated(SettingsViewData.self, ticket: ticket)
        try await f.cache.store(try fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        try await f.cache.markOutdated(SettingsViewData.self, ticket: ticket)
        let cached = try #require(await f.cache.read(SettingsViewData.self, ticket: ticket))
        #expect(!cached.isFresh)
        try await f.cache.store(try fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        #expect(try #require(await f.cache.read(SettingsViewData.self, ticket: ticket)).isFresh)
    }

    @Test func removedCopyIsGoneInEveryVariant() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.remove(SettingsViewData.self, ticket: ticket)
        try await f.cache.store(try fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        try await f.cache.store(
            try fixture("recovery-7"), as: RecoveryViewData.self, variant: .range(.week), ticket: ticket)
        try await f.cache.remove(RecoveryViewData.self, ticket: ticket)
        #expect(await f.cache.read(RecoveryViewData.self, variant: .range(.week), ticket: ticket) == nil)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket) != nil)
        try await f.cache.remove(SettingsViewData.self, ticket: ticket)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket) == nil)
    }

    @Test func roundTripKeepsTheBytes() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        let body = try fixture("settings")
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket) == nil)
        try await f.cache.store(body, as: SettingsViewData.self, ticket: ticket)
        let cached = try #require(await f.cache.read(SettingsViewData.self, ticket: ticket))
        #expect(cached.value == (try decodeSettings(body)))
        #expect(cached.savedAt == f.clock.now)
        #expect(cached.isFresh)
        #expect(!cached.isFromAnotherDay)
        let entry = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: f.onlyFile())) as? [String: Any])
        #expect(Data(base64Encoded: try #require(entry["body"] as? String)) == body)
    }

    @Test func freshForFifteenMinutes() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        f.clock.advance(15 * 60 - 1)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket)?.isFresh == true)
        f.clock.advance(1)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket)?.isFresh == false)
        f.clock.advance(-16 * 60)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket)?.isFresh == false)
    }

    @Test func ignoredAfterThirtyDays() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        f.clock.advance(30 * 86_400)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket) != nil)
        f.clock.advance(1)
        #expect(await f.cache.read(SettingsViewData.self, ticket: ticket) == nil)
        #expect(f.files.isEmpty)
    }

    @Test func badFilesAreDeleted() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        let body = try fixture("settings")
        let oldVersion = try JSONSerialization.data(withJSONObject: [
            "version": 0, "savedAt": f.clock.now.timeIntervalSince1970, "body": body.base64EncodedString(),
        ])
        let wrongShape = try JSONSerialization.data(withJSONObject: [
            "version": 1, "savedAt": f.clock.now.timeIntervalSince1970,
            "body": Data(#"{"profile":1}"#.utf8).base64EncodedString(),
        ])
        for bad in [Data("not json".utf8), Data(), oldVersion, wrongShape] {
            try await f.cache.store(body, as: SettingsViewData.self, ticket: ticket)
            try bad.write(to: f.onlyFile())
            #expect(await f.cache.read(SettingsViewData.self, ticket: ticket) == nil)
            #expect(f.files.isEmpty)
        }
    }

    @Test func homeIsStaleOnceItsDayIsOver() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        // 23:59 in New York: already the next day in UTC.
        setClock(f.clock, to: Instant("2026-12-23T04:59:00Z")!.date)
        let ticket = try await f.signIn()
        try await f.cache.store(fixture("home"), as: HomeViewData.self, ticket: ticket)
        let before = try #require(await f.cache.read(HomeViewData.self, ticket: ticket))
        #expect(before.isFresh)
        #expect(!before.isFromAnotherDay)
        f.clock.advance(120)
        let after = try #require(await f.cache.read(HomeViewData.self, ticket: ticket))
        #expect(!after.isFresh)
        #expect(after.isFromAnotherDay)
    }

    @Test func dayIsTakenFromTheViewsTimezone() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        // The 22nd in New York, the 23rd in Auckland.
        setClock(f.clock, to: recordedNoon)
        let ticket = try await f.signIn()
        let body = try edited("home") { $0["timezone"] = "Pacific/Auckland" }
        try await f.cache.store(body, as: HomeViewData.self, ticket: ticket)
        #expect(await f.cache.read(HomeViewData.self, ticket: ticket)?.isFromAnotherDay == true)
    }

    @Test func unknownTimezoneIsNeverFresh() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        let body = try edited("home") { $0["timezone"] = "Nowhere/Unknown" }
        try await f.cache.store(body, as: HomeViewData.self, ticket: ticket)
        let now = try #require(await f.cache.read(HomeViewData.self, ticket: ticket))
        #expect(!now.isFresh)
        #expect(!now.isFromAnotherDay)
        f.clock.advance(86_400)
        #expect(await f.cache.read(HomeViewData.self, ticket: ticket)?.isFromAnotherDay == true)
    }

    @Test func anotherUserRemovesTheEarlierOne() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let first = try await f.signIn("user-1")
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: first)
        #expect(await f.cache.ticket(for: "user-2") == nil)
        let second = try await f.signIn("user-2")
        #expect(await f.cache.read(SettingsViewData.self, ticket: second) == nil)
        #expect(await f.cache.read(SettingsViewData.self, ticket: first) == nil)
        #expect(f.files.isEmpty)
    }

    @Test func sameUserKeepsEntriesAcrossLaunches() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        // A refreshed token emits the same user again; the ticket stays good.
        _ = try await f.signIn()
        #expect(await f.cache.isCurrent(ticket))

        let relaunched = ViewCache(directory: f.directory, now: { startTime })
        try await relaunched.follow(.signedIn(userId: "user-1", email: ""))
        let again = try #require(await relaunched.ticket(for: "user-1"))
        #expect(await relaunched.read(SettingsViewData.self, ticket: again) != nil)
    }

    @Test func signedOutAtLaunchRemovesLeftovers() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        let relaunched = ViewCache(directory: f.directory)
        try await relaunched.follow(.signedOut)
        #expect(f.files.isEmpty)
    }

    @Test func lateWriteAfterSignOutIsDropped() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.follow(.signedOut)
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        #expect(f.files.isEmpty)
        // Signing in again does not bring the old request back.
        _ = try await f.signIn()
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        #expect(f.files.isEmpty)
    }

    @Test(arguments: ["../../escape", "..", "a/b\\c", "C:\\Windows", "."])
    func userIdsCannotLeaveTheDirectory(userId: String) async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let name = ViewCache.directoryName(for: userId)
        #expect(name.allSatisfy { $0 == "u" || $0.isHexDigit })
        let ticket = try await f.signIn(userId)
        try await f.cache.store(fixture("settings"), as: SettingsViewData.self, ticket: ticket)
        #expect(f.files == ["\(name)/settings.json"])
    }

    /// Only `CacheableView` types can be passed to `store` and `read`; the compiler refuses the rest
    /// (rule P34-2). This pins the list of stored names, so adding one is a deliberate change.
    @Test func storedViewNames() {
        #expect(HomeViewData.cacheKey == "home")
        #expect(SettingsViewData.cacheKey == "settings")
        #expect(RecoveryViewData.cacheKey == "recovery")
        #expect(GoalsViewData.cacheKey == "goals")
        #expect(CoachViewData.cacheKey == "coach")
        #expect(RecoveryViewData.freshness == 10 * 60)
        #expect(GoalsViewData.freshness == 60 * 60 && CoachViewData.freshness == 60 * 60)
    }

    @Test func goalsAndCoachAreStored() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        try await f.cache.store(fixture("goals"), as: GoalsViewData.self, ticket: ticket)
        try await f.cache.store(fixture("coach"), as: CoachViewData.self, ticket: ticket)
        #expect(await f.cache.read(GoalsViewData.self, ticket: ticket)?.value.goals.count == 5)
        #expect(await f.cache.read(CoachViewData.self, ticket: ticket)?.value.pending.count == 15)
    }

    @Test func oneRecoveryRangeIsNeverShownForAnother() async throws {
        let f = CacheFixture()
        defer { f.remove() }
        let ticket = try await f.signIn()
        let week = ViewVariant<RecoveryViewData>.range(.week)
        let month = ViewVariant<RecoveryViewData>.range(.month)
        try await f.cache.store(fixture("recovery-7"), as: RecoveryViewData.self, variant: week, ticket: ticket)
        #expect(await f.cache.read(RecoveryViewData.self, variant: month, ticket: ticket) == nil)
        #expect(await f.cache.read(RecoveryViewData.self, ticket: ticket) == nil)
        try await f.cache.store(fixture("recovery-30"), as: RecoveryViewData.self, variant: month, ticket: ticket)
        #expect(await f.cache.read(RecoveryViewData.self, variant: week, ticket: ticket)?.value.range == 7)
        #expect(await f.cache.read(RecoveryViewData.self, variant: month, ticket: ticket)?.value.range == 30)
        try await f.cache.markOutdated(RecoveryViewData.self, ticket: ticket)
        #expect(await f.cache.read(RecoveryViewData.self, variant: week, ticket: ticket)?.isFresh == false)
        #expect(await f.cache.read(RecoveryViewData.self, variant: month, ticket: ticket)?.isFresh == false)
    }
}

@MainActor
private final class Recorder {
    var events: [ViewEvent<SettingsViewData>] = []
    var state = ViewState<SettingsViewData>()

    func apply(_ event: ViewEvent<SettingsViewData>) {
        events.append(event)
        state.apply(event)
    }

    var names: [String] {
        events.map {
            switch $0 {
            case .cached: "cached"
            case .fetching: "fetching"
            case .fetched: "fetched"
            case .failed: "failed"
            case .cancelled: "cancelled"
            }
        }
    }
}

private struct LoaderFixture {
    let files = CacheFixture()
    let harness: Harness
    let loader: ViewLoader<SettingsViewData>

    init(_ handler: @escaping StubTransport.Handler) {
        harness = Harness(handler: handler)
        let clock = files.clock
        loader = ViewLoader(api: harness.api, cache: files.cache, now: { clock.now })
    }

    @MainActor func load(force: Bool = false) async -> Recorder {
        let recorder = Recorder()
        await loader.load(userId: "user-1", force: force) { recorder.apply($0) }
        return recorder
    }
}

private func settingsReply(name: String = "Alex") throws -> HTTPResponse {
    HTTPResponse(
        status: 200,
        data: try edited("settings") { object in edit(&object, "profile") { $0["display_name"] = name } })
}

@Suite struct ViewLoaderTests {
    @Test func firstLoadFetchesAndStores() async throws {
        let answer = try settingsReply()
        let f = LoaderFixture { _ in answer }
        defer { f.files.remove() }
        _ = try await f.files.signIn()
        let result = await f.load()
        #expect(await result.names == ["fetching", "fetched"])
        #expect(await result.state.content?.value.profile.displayName == "Alex")
        #expect(await result.state.error == nil)
        #expect(f.files.files.count == 1)
    }

    @Test func freshCopyIsNotFetchedAgainUnlessForced() async throws {
        let answer = try settingsReply()
        let f = LoaderFixture { _ in answer }
        defer { f.files.remove() }
        _ = try await f.files.signIn()
        _ = await f.load()
        #expect(await f.load().names == ["cached"])
        #expect(await f.harness.transport.apiRequests.count == 1)
        #expect(await f.load(force: true).names == ["cached", "fetching", "fetched"])
        #expect(await f.harness.transport.apiRequests.count == 2)
    }

    @Test func failureKeepsTheCachedData() async throws {
        let answer = try settingsReply()
        let f = LoaderFixture { _ in answer }
        defer { f.files.remove() }
        _ = try await f.files.signIn()
        _ = await f.load()
        await f.harness.transport.setHandler { _ in throw URLError(.notConnectedToInternet) }
        f.files.clock.advance(20 * 60)
        let result = await f.load()
        #expect(await result.names == ["cached", "fetching", "failed"])
        #expect(await result.state.content?.value.profile.displayName == "Alex")
        #expect(await result.state.error?.isRetryable == true)
        #expect(await !result.state.isFetching)
        #expect(await !result.state.isLoading)
    }

    @Test func failureWithoutDataIsAnError() async throws {
        let f = LoaderFixture { _ in reply(500) }
        defer { f.files.remove() }
        _ = try await f.files.signIn()
        let result = await f.load()
        #expect(await result.names == ["fetching", "failed"])
        #expect(await result.state.content == nil)
        #expect(await result.state.error != nil)
        #expect(f.files.files.isEmpty)
    }

    @Test func cancellationIsNotAnError() async throws {
        let f = LoaderFixture { _ in throw CancellationError() }
        defer { f.files.remove() }
        _ = try await f.files.signIn()
        let result = await f.load()
        #expect(await result.names == ["fetching", "cancelled"])
        #expect(await result.state.error == nil)
    }

    @Test func answerAfterSignOutIsDropped() async throws {
        let gate = Gate()
        let answer = try settingsReply()
        let f = LoaderFixture { _ in
            await gate.wait()
            return answer
        }
        defer { f.files.remove() }
        _ = try await f.files.signIn()
        async let running = f.load()
        await gate.waitForArrival()
        try await f.files.cache.follow(.signedOut)
        await gate.open()
        let result = await running
        #expect(await result.names == ["fetching", "cancelled"])
        #expect(await result.state.content == nil)
        #expect(f.files.files.isEmpty)
    }

    @Test func variantIsAskedForAndStoredApart() async throws {
        let files = CacheFixture()
        defer { files.remove() }
        let body = String(decoding: try fixture("recovery-7"), as: UTF8.self)
        let harness = Harness { _ in reply(200, body) }
        let loader = ViewLoader<RecoveryViewData>(api: harness.api, cache: files.cache, variant: .range(.week))
        _ = try await files.signIn()
        await loader.load(userId: "user-1") { _ in }
        let url = await harness.transport.apiRequests.first?.url
        #expect(url?.query == "range=7")
        #expect(files.files.map { $0.split(separator: "/").last } == ["recovery-7.json"])
    }

    @Test func stateStartsLoadingAndResets() throws {
        var state = ViewState<SettingsViewData>()
        #expect(state.isLoading)
        let value = try decodeSettings(fixture("settings"))
        state.apply(.fetched(value, savedAt: startTime))
        #expect(!state.isLoading)
        state.reset()
        #expect(state.content == nil)
        #expect(state.isLoading)
    }
}
