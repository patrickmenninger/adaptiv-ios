import Foundation

/// Counts of one day and feature, as `POST /v1/usage` takes them.
public struct UsageBatch: Codable, Sendable, Equatable {
    public struct Item: Codable, Sendable, Equatable {
        public let name: String
        public let day: CalendarDate
        public let count: Int
    }

    /// Lower-case, as the API wants its ids. The server counts a batch once, however often it arrives.
    public let batch: String
    public let items: [Item]
}

/// How often each feature was used, kept in a file until the server has it. Holds names and days only.
///
/// Counting never fails for the caller: a file that cannot be read or written costs the counts, nothing else.
public actor UsageCounter {
    private struct Stored: Codable {
        /// "2026-12-24 home" to its count.
        var counts: [String: Int] = [:]
        /// Taken out of `counts` and sent, but not yet known to have arrived.
        var sending: UsageBatch?
    }

    private static let largestBatch = 400
    /// The server refuses older days.
    private static let keptDays = 85

    private let file: URL
    private let today: @Sendable () -> CalendarDate?
    private var stored: Stored
    private var isSending = false

    public init(file: URL, today: @escaping @Sendable () -> CalendarDate? = { UsageCounter.deviceDay() }) {
        self.file = file
        self.today = today
        stored = (try? JSONDecoder().decode(Stored.self, from: Data(contentsOf: file))) ?? Stored()
    }

    /// Today by the device's calendar.
    public static func deviceDay() -> CalendarDate? {
        DateText.today(in: TimeZone.current.identifier) ?? DateText.today(in: "UTC")
    }

    public func count(_ feature: UsageFeature) {
        guard let today = today() else { return }
        stored.counts["\(today) \(feature.rawValue)", default: 0] += 1
        save()
    }

    /// Sends what has been counted. What was not answered is sent again next time, as the same batch.
    public func send(_ post: @Sendable (UsageBatch) async throws -> Void) async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        while let batch = nextBatch() {
            do {
                try await post(batch)
            } catch APIError.badRequest {
                // It would be refused for ever.
            } catch {
                return
            }
            stored.sending = nil
            save()
        }
    }

    private func nextBatch() -> UsageBatch? {
        if let sending = stored.sending { return sending }
        guard let today = today(), let oldest = try? CalendarMath.addDays(today, -Self.keptDays) else { return nil }
        var items: [UsageBatch.Item] = []
        for key in stored.counts.keys.sorted() {
            let parts = key.split(separator: " ", maxSplits: 1).map(String.init)
            guard parts.count == 2, let day = CalendarDate(parts[0]), day >= oldest, let count = stored.counts[key]
            else {
                stored.counts[key] = nil
                continue
            }
            if items.count == Self.largestBatch { break }
            items.append(UsageBatch.Item(name: parts[1], day: day, count: min(count, 10_000)))
            stored.counts[key] = nil
        }
        guard !items.isEmpty else { return nil }
        let batch = UsageBatch(batch: UUID().uuidString.lowercased(), items: items)
        stored.sending = batch
        save()
        return batch
    }

    private func save() {
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(stored).write(to: file, options: .atomic)
    }
}
