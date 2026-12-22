import Foundation

/// `GET /v1/views/history` (`HistoryView` in api.md): finished sessions, newest first.
///
/// Not a `CacheableView` (decision A4-4).
public struct HistoryViewData: Sendable, Equatable, Decodable {
    public struct Row: Sendable, Equatable, Identifiable, Decodable {
        public let id: UUID
        public let kind: ServerValue<WorkoutKind>
        public let status: ServerValue<SessionStatus>
        public let source: ServerValue<SessionSource>
        public let startedAt: Instant
        public let activeDurationS: Int?
        public let planTitle: String?
        public let sport: ServerValue<Sport>?
        public let setCount: Int
        public let exerciseCount: Int
        public let deviationCount: Int
        /// Entered results only; Garmin's values come from `HistoryGarminViewData`.
        public let distanceM: Double?
        public let durationS: Int?

        private enum CodingKeys: String, CodingKey {
            case id, kind, status, source, sport
            case startedAt = "started_at"
            case activeDurationS = "active_duration_s"
            case planTitle = "plan_title"
            case setCount = "set_count"
            case exerciseCount = "exercise_count"
            case deviationCount = "deviation_count"
            case distanceM = "distance_m"
            case durationS = "duration_s"
        }
    }

    public let rows: [Row]
    /// Passed back unchanged for the next, older page.
    public let nextCursor: String?
    public let timezone: String
    public let distanceUnit: DistanceUnit
}

/// `GET /v1/views/history/garmin` (`HistoryGarminView` in api.md): the activities linked to sessions.
///
/// Garmin activity data, so never a `CacheableView` (rule P34-2).
public struct HistoryGarminViewData: Sendable, Equatable, Decodable {
    /// By session id. A session without a linked activity is absent.
    public let links: [UUID: LinkedActivity]

    private enum CodingKeys: String, CodingKey {
        case links
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try values.decode([String: LinkedActivity].self, forKey: .links)
        var links: [UUID: LinkedActivity] = [:]
        for (key, value) in raw {
            // A key that is not an id would otherwise make a link disappear without a trace.
            guard let id = UUID(uuidString: key) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .links, in: values, debugDescription: "A key of links is not a UUID")
            }
            links[id] = value
        }
        self.links = links
    }
}
