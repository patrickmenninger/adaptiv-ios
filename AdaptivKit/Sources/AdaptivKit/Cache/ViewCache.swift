import Foundation

/// A view read from the cache.
public struct CachedView<View: CacheableView>: Sendable, Equatable {
    public let value: View
    public let savedAt: Date
    /// No fetch is needed.
    public let isFresh: Bool
    /// The view's `today` is no longer today in its timezone, so a screen must not present it as today.
    public let isFromAnotherDay: Bool
}

/// Proof that a request started while a user was signed in. After a sign-out or a change of user
/// it is no longer accepted, so a late answer cannot be written back.
public struct CacheTicket: Sendable, Equatable {
    let userId: String
    let generation: Int
}

/// The last answer of each cacheable view, per user, as files in one directory.
///
/// The files hold the server's bytes as received. A file that cannot be read, has another format
/// version or is too old is deleted and treated as missing.
public actor ViewCache {
    static let formatVersion = 1
    static let maxAge: TimeInterval = 30 * 24 * 60 * 60

    private struct Entry: Codable {
        let version: Int
        /// Seconds since 1970.
        let savedAt: Double
        let body: Data
        /// Set after a write: the copy may still be shown, but must be fetched again.
        var outdated: Bool?
    }

    private let directory: URL
    private let now: @Sendable () -> Date
    private let writingOptions: Data.WritingOptions
    private let prepareDirectory: @Sendable (URL) throws -> Void

    private var userId: String?
    private var generation = 0

    /// - Parameters:
    ///   - directory: Owned by the cache: everything in it may be deleted.
    ///   - writingOptions: File protection for the entries; writes are always atomic.
    ///   - prepareDirectory: Called with `directory` after it is created, to exclude it from backup.
    public init(
        directory: URL,
        now: @escaping @Sendable () -> Date = { Date() },
        writingOptions: Data.WritingOptions = [],
        prepareDirectory: @escaping @Sendable (URL) throws -> Void = { _ in }
    ) {
        self.directory = directory
        self.now = now
        self.writingOptions = writingOptions.union(.atomic)
        self.prepareDirectory = prepareDirectory
    }

    // MARK: - Who is signed in

    /// Keeps the cache in step with the sign-in. Call for every auth state, the first one included.
    /// Throws if files could not be removed.
    public func follow(_ state: AuthState) throws {
        switch state {
        case .signedOut: try removeAll()
        case .signedIn(let userId, _): try activate(userId: userId)
        }
    }

    /// Removes every user's entries and stops accepting earlier tickets.
    public func removeAll() throws {
        userId = nil
        generation += 1
        try removeEntries(keeping: nil)
    }

    /// Removes the entries of every other user.
    func activate(userId newUserId: String) throws {
        if newUserId != userId {
            userId = newUserId
            generation += 1
        }
        try removeEntries(keeping: Self.directoryName(for: newUserId))
    }

    /// Nil unless `userId` is the signed-in user.
    public func ticket(for userId: String) -> CacheTicket? {
        guard userId == self.userId else { return nil }
        return CacheTicket(userId: userId, generation: generation)
    }

    public func isCurrent(_ ticket: CacheTicket) -> Bool {
        ticket.generation == generation && ticket.userId == userId
    }

    // MARK: - Entries

    /// Stores the bytes a view was decoded from. Does nothing for a ticket that is no longer current.
    public func store<View: CacheableView>(
        _ body: Data, as type: View.Type, variant: ViewVariant<View>? = nil, ticket: CacheTicket
    ) throws {
        guard isCurrent(ticket) else { return }
        let file = fileURL(userId: ticket.userId, key: Self.key(type, variant))
        let manager = FileManager.default
        try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try prepareDirectory(directory)
        let entry = Entry(version: Self.formatVersion, savedAt: now().timeIntervalSince1970, body: body)
        try JSONEncoder().encode(entry).write(to: file, options: writingOptions)
    }

    /// Keeps the copy but marks it as no longer fresh, because a write changed what it shows. Every
    /// variant of the view is marked.
    public func markOutdated<View: CacheableView>(_ type: View.Type, ticket: CacheTicket) throws {
        guard isCurrent(ticket) else { return }
        for file in try files(of: type, userId: ticket.userId) {
            try markOutdated(file: file)
        }
    }

    /// Deletes the copy, because showing what it holds would be wrong. Every variant is deleted.
    public func remove<View: CacheableView>(_ type: View.Type, ticket: CacheTicket) throws {
        guard isCurrent(ticket) else { return }
        for file in try files(of: type, userId: ticket.userId) {
            try FileManager.default.removeItem(at: file)
        }
    }

    private func files<View: CacheableView>(of type: View.Type, userId: String) throws -> [URL] {
        let folder = fileURL(userId: userId, key: type.cacheKey).deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0 == "\(type.cacheKey).json" || $0.hasPrefix("\(type.cacheKey)-") }
            .map { folder.appendingPathComponent($0, isDirectory: false) }
    }

    private func markOutdated(file: URL) throws {
        var entry = try JSONDecoder().decode(Entry.self, from: Data(contentsOf: file))
        entry.outdated = true
        try JSONEncoder().encode(entry).write(to: file, options: writingOptions)
    }

    public func read<View: CacheableView>(
        _ type: View.Type, variant: ViewVariant<View>? = nil, ticket: CacheTicket
    ) -> CachedView<View>? {
        guard isCurrent(ticket) else { return nil }
        let file = fileURL(userId: ticket.userId, key: Self.key(type, variant))
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let moment = now()
        guard let data = try? Data(contentsOf: file),
            let entry = try? JSONDecoder().decode(Entry.self, from: data),
            entry.version == Self.formatVersion,
            moment.timeIntervalSince1970 - entry.savedAt <= Self.maxAge,
            let value = try? JSONDecoder().decode(type, from: entry.body)
        else {
            // If it cannot be removed either, it is rejected again next time.
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        let savedAt = Date(timeIntervalSince1970: entry.savedAt)
        let age = moment.timeIntervalSince(savedAt)
        var otherDay = false
        var unverifiableDay = false
        if let stamp = value.dayStamp {
            if let today = DateText.today(in: stamp.timezone, now: moment) {
                otherDay = today != stamp.today
            } else {
                // This device does not know the timezone: always fetch, and give up on "today" after a day.
                unverifiableDay = true
                otherDay = age >= 24 * 60 * 60
            }
        }
        // A negative age means the clock went back, so the age is unknown.
        let isFresh =
            age >= 0 && age < type.freshness && !otherDay && !unverifiableDay && entry.outdated != true
        return CachedView(value: value, savedAt: savedAt, isFresh: isFresh, isFromAnotherDay: otherDay)
    }

    // MARK: - Files

    /// Hex of the id's bytes, so no id can name a path outside the directory.
    static func directoryName(for userId: String) -> String {
        "u" + userId.utf8.map { String($0 >> 4, radix: 16) + String($0 & 0x0f, radix: 16) }.joined()
    }

    private static func key<View: CacheableView>(_ type: View.Type, _ variant: ViewVariant<View>?) -> String {
        variant.map { "\(type.cacheKey)-\($0.name)" } ?? type.cacheKey
    }

    private func fileURL(userId: String, key: String) -> URL {
        directory
            .appendingPathComponent(Self.directoryName(for: userId), isDirectory: true)
            .appendingPathComponent("\(key).json", isDirectory: false)
    }

    private func removeEntries(keeping name: String?) throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return }
        for item in try manager.contentsOfDirectory(atPath: directory.path) where item != name {
            try manager.removeItem(at: directory.appendingPathComponent(item))
        }
    }
}
