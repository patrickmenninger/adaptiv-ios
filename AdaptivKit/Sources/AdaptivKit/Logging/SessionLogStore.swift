import Foundation

/// The logs of running sessions, one file per session in a directory of the app's own.
///
/// Every write is complete on disk when the call returns, so the app may be killed right after a tap.
/// The app and a Live Activity intent must share one instance: reading, changing and writing are one
/// step under its lock. A `transform` must not call the store again.
///
/// Observers are told of every change after it is on disk and outside the lock, so they may read the
/// store. Changes made on several threads may be told out of order: read the store for the latest.
public final class SessionLogStore: @unchecked Sendable {
    public enum Unreadable: Sendable, Equatable {
        /// Not a log: damaged, or written by something else.
        case corrupt
        case otherVersion
        case otherSession
    }

    public enum Read: Sendable, Equatable {
        case none
        case log(SessionLog)
        /// A file was there and is now kept beside it under `movedTo`, never overwritten.
        case unreadable(Unreadable, movedTo: URL)
    }

    private struct Header: Decodable {
        let v: Int
        let sessionId: UUID
    }

    private let directory: URL
    private let lock = NSLock()
    private var ended: Set<UUID> = []
    /// Unreadable files `loadOrCreate` has already reported.
    private var reported: Set<URL> = []
    private var observers: [UUID: @Sendable (UUID, SessionLog?) -> Void] = [:]

    public init(directory: URL) {
        self.directory = directory
    }

    // MARK: - Observing

    /// - Parameter observer: Gets the session and its new log, nil when the session ended.
    /// - Returns: what `removeObserver` takes.
    @discardableResult
    public func addObserver(_ observer: @escaping @Sendable (UUID, SessionLog?) -> Void) -> UUID {
        let token = UUID()
        lock.withLock { observers[token] = observer }
        return token
    }

    public func removeObserver(_ token: UUID) {
        lock.withLock { observers[token] = nil }
    }

    /// One element after changes of this session; the reader takes the latest from the store.
    public func changes(of sessionId: UUID) -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let token = addObserver { id, _ in
            if id == sessionId { continuation.yield() }
        }
        continuation.onTermination = { [weak self] _ in self?.removeObserver(token) }
        return stream
    }

    private func tell(_ sessionId: UUID, _ log: SessionLog?) {
        for observer in lock.withLock({ Array(observers.values) }) { observer(sessionId, log) }
    }

    // MARK: - Reading and writing

    /// Throws when a file is there and cannot be read at all, such as before the first unlock; it is
    /// then left alone. An unreadable log is reported until a new one is written.
    public func read(_ sessionId: UUID) throws -> Read {
        try lock.withLock { try load(sessionId) }
    }

    /// Replaces the log. Nothing happens for an ended session.
    public func write(_ log: SessionLog, now: Date) throws {
        let saved: SessionLog? = try lock.withLock {
            guard !ended.contains(log.sessionId) else { return nil }
            // A file that cannot be read is moved aside first.
            _ = try load(log.sessionId)
            return try save(log, now: now)
        }
        if let saved { tell(log.sessionId, saved) }
    }

    /// The stored log, else the one `make` returns, which is stored. An unreadable file is reported and
    /// nothing is made: call again once the athlete has been told. Nil for an ended session.
    public func loadOrCreate(_ sessionId: UUID, now: Date, make: () -> SessionLog) throws -> Read? {
        var created: SessionLog?
        let read: Read? = try lock.withLock { () -> Read? in
            guard !ended.contains(sessionId) else { return nil }
            let found = try load(sessionId)
            switch found {
            case .log: return found
            case .unreadable(_, let moved) where !reported.contains(moved):
                reported.insert(moved)
                return found
            case .none, .unreadable:
                let log = make()
                created = try save(log, now: now)
                return .log(log)
            }
        }
        if let created { tell(sessionId, created) }
        return read
    }

    /// Changes the stored log in one step. Nil, and `transform` is not called, when there is no readable
    /// log or the session ended. A transform that changes nothing writes nothing.
    @discardableResult
    public func update<Result>(
        _ sessionId: UUID, now: Date, _ transform: (inout SessionLog) throws -> Result
    ) throws -> Result? {
        var changed: SessionLog?
        let result: Result? = try lock.withLock { () -> Result? in
            guard !ended.contains(sessionId), case .log(let old) = try load(sessionId) else { return nil }
            var log = old
            let result = try transform(&log)
            if log != old { changed = try save(log, now: now) }
            return result
        }
        if let changed { tell(sessionId, changed) }
        return result
    }

    /// After the server confirmed finish or discard: removes the log and the start mark, and ignores
    /// later writes. A file that was moved aside is kept.
    public func end(_ sessionId: UUID) throws {
        // Told also when a file cannot be removed: the session has ended.
        defer { tell(sessionId, nil) }
        try lock.withLock {
            ended.insert(sessionId)
            for file in [fileURL(sessionId), markURL(sessionId)]
            where FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Whether this device holds something of a strength session: a log, or one that cannot be read and
    /// still has to be reported.
    public func holdsStrengthLog(_ sessionId: UUID) -> Bool {
        lock.withLock {
            switch try? load(sessionId) {
            case .log(let log): log.info?.isStrength == true
            case .unreadable: true
            case .some(.none), nil: false
            }
        }
    }

    /// Whether this device holds a readable log of a strength workout that is still running.
    public func holdsRunningStrengthLog(_ sessionId: UUID) -> Bool {
        lock.withLock {
            guard case .log(let log)? = try? load(sessionId) else { return false }
            return log.info?.isStrength == true && !log.isOver
        }
    }

    /// Whether this device holds a readable log of a cardio session.
    public func holdsCardioLog(_ sessionId: UUID) -> Bool {
        lock.withLock {
            if case .log(let log)? = try? load(sessionId) { log.info?.isStrength == false } else { false }
        }
    }

    // MARK: - The start mark

    /// Records that this device started the session, before there is a log for it.
    public func markStartedHere(_ sessionId: UUID) throws {
        try lock.withLock {
            guard !ended.contains(sessionId) else { return }
            try prepare()
            try Data().write(to: markURL(sessionId), options: Self.writingOptions)
        }
    }

    public func wasStartedHere(_ sessionId: UUID) -> Bool {
        lock.withLock { FileManager.default.fileExists(atPath: markURL(sessionId).path) }
    }

    // MARK: - Files

    private static var writingOptions: Data.WritingOptions {
        #if os(iOS)
            [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
            [.atomic]
        #endif
    }

    private func fileURL(_ sessionId: UUID) -> URL {
        directory.appendingPathComponent("\(sessionId.wire).json", isDirectory: false)
    }

    private func markURL(_ sessionId: UUID) -> URL {
        directory.appendingPathComponent("\(sessionId.wire).started", isDirectory: false)
    }

    private func asidePrefix(_ sessionId: UUID) -> String {
        "\(sessionId.wire).unreadable-"
    }

    private func prepare() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if canImport(Darwin)
            var url = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        #endif
    }

    @discardableResult
    private func save(_ log: SessionLog, now: Date) throws -> SessionLog {
        var log = log
        log.savedAt = Instant(logging: now)
        try prepare()
        try JSONEncoder().encode(log).write(to: fileURL(log.sessionId), options: Self.writingOptions)
        return log
    }

    private func load(_ sessionId: UUID) throws -> Read {
        guard !ended.contains(sessionId) else { return .none }
        let manager = FileManager.default
        let file = fileURL(sessionId)
        guard manager.fileExists(atPath: file.path) else {
            return try asideFile(sessionId) ?? .none
        }
        let data = try Data(contentsOf: file)
        if let log = try? JSONDecoder().decode(SessionLog.self, from: data), log.sessionId == sessionId {
            return .log(log)
        }
        let reason = Self.reason(data, sessionId: sessionId)
        let aside = directory.appendingPathComponent(
            "\(asidePrefix(sessionId))\(Self.tag(reason))-\(UUID().wire).json", isDirectory: false)
        try manager.moveItem(at: file, to: aside)
        return .unreadable(reason, movedTo: aside)
    }

    /// The file moved aside earlier, while no new log has been written.
    private func asideFile(_ sessionId: UUID) throws -> Read? {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return nil }
        let prefix = asidePrefix(sessionId)
        guard let name = try manager.contentsOfDirectory(atPath: directory.path).filter({ $0.hasPrefix(prefix) })
            .sorted().first
        else { return nil }
        let reason: Unreadable =
            [.otherVersion, .otherSession].first { name.hasPrefix("\(prefix)\(Self.tag($0))-") } ?? .corrupt
        return .unreadable(reason, movedTo: directory.appendingPathComponent(name, isDirectory: false))
    }

    private static func tag(_ reason: Unreadable) -> String {
        switch reason {
        case .corrupt: "corrupt"
        case .otherVersion: "version"
        case .otherSession: "session"
        }
    }

    private static func reason(_ data: Data, sessionId: UUID) -> Unreadable {
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { return .corrupt }
        if header.v != SessionLog.version { return .otherVersion }
        return header.sessionId != sessionId ? .otherSession : .corrupt
    }
}
