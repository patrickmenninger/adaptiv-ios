import Foundation

/// The workouts finished on this phone whose big records have not been shown yet: only their ids and when
/// they were finished. A run's records may come hours later, with Garmin's recording.
@MainActor
final class RecordWatch {
    static let shared = RecordWatch()

    private static let key = "records.waiting"
    /// Garmin has synced by then, or it never will.
    private static let longest: TimeInterval = 3 * 24 * 60 * 60

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var waiting: [String: Date] {
        get {
            let stored = defaults.dictionary(forKey: Self.key) as? [String: Date] ?? [:]
            return stored.filter { $0.value.timeIntervalSinceNow > -Self.longest }
        }
        set { defaults.set(newValue, forKey: Self.key) }
    }

    /// Newest first.
    var sessions: [UUID] {
        waiting.sorted { $0.value > $1.value }.compactMap { UUID(uuidString: $0.key) }
    }

    func finished(_ session: UUID) { waiting[session.uuidString] = Date() }

    /// Whether the records of this workout are to be shown now; each is shown once.
    func takes(_ session: UUID, hasRecords: Bool) -> Bool {
        guard hasRecords, waiting[session.uuidString] != nil else { return false }
        waiting[session.uuidString] = nil
        return true
    }
}
