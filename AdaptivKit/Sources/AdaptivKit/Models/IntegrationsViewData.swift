import Foundation

/// `GET /v1/views/integrations` (`IntegrationsView` in api.md): the sync status.
public struct IntegrationsViewData: Sendable, Equatable, Decodable {
    /// The state of a source's sync.
    public enum SyncStatus: String, Hashable, Sendable {
        case neverSynced = "never_synced"
        case ok, error
        case authError = "auth_error"
    }

    public struct Garmin: Sendable, Equatable, Decodable {
        public struct SyncPermission: Sendable, Equatable, Decodable {
            public enum Reason: String, Hashable, Sendable {
                case notConfigured = "not_configured"
                case notOwner = "not_owner"
            }

            public let allowed: Bool
            public let reason: ServerValue<Reason>?
            /// The last run did not succeed: a sync now is a `manual_retry`.
            public let retry: Bool
        }

        public struct KeyExpiry: Sendable, Equatable, Decodable {
            public enum State: String, Hashable, Sendable {
                case unknown, ok, soon, expired
                case authError = "auth_error"
            }

            public let state: ServerValue<State>
            public let daysLeft: Int?
        }

        public let configured: Bool
        public let connected: Bool
        /// Nil before the first attempt.
        public let status: ServerValue<SyncStatus>?
        public let lastAttemptAt: Instant?
        public let lastSuccessAt: Instant?
        public let lastError: String?
        /// What to tell the user to do.
        public let action: String?
        public let backoffUntil: Instant?
        public let backingOff: Bool
        /// Local hour of the daily full sync.
        public let dailySyncHour: Int
        public let sync: SyncPermission
        public let keyExpiresOn: CalendarDate?
        public let keyExpiry: KeyExpiry

        private enum CodingKeys: String, CodingKey {
            case configured, connected, status, action, backingOff, dailySyncHour, sync, keyExpiry
            case lastAttemptAt = "last_attempt_at"
            case lastSuccessAt = "last_success_at"
            case lastError = "last_error"
            case backoffUntil = "backoff_until"
            case keyExpiresOn = "key_expires_on"
        }
    }

    public struct MyNetDiary: Sendable, Equatable, Decodable {
        public let configured: Bool
        public let connected: Bool
        public let status: ServerValue<SyncStatus>?
        public let lastAttemptAt: Instant?
        public let lastSuccessAt: Instant?
        public let lastError: String?
        public let action: String?

        private enum CodingKeys: String, CodingKey {
            case configured, connected, status, action
            case lastAttemptAt = "last_attempt_at"
            case lastSuccessAt = "last_success_at"
            case lastError = "last_error"
        }
    }

    /// One Garmin sync run.
    public struct Run: Sendable, Equatable, Identifiable, Decodable {
        public enum Trigger: String, Hashable, Sendable {
            case cron, manual
            case manualRetry = "manual_retry"
            case firstSync = "first_sync"
            case weekly
        }

        public enum Tier: String, Hashable, Sendable {
            case fast, hourly, daily
        }

        public enum Status: String, Hashable, Sendable {
            case running, succeeded, partial, failed
        }

        public struct AreaCounts: Sendable, Equatable, Decodable {
            public let label: String
            public let read: Int
            public let inserted: Int
            public let updated: Int
            public let unchanged: Int
            public let empty: Int
            public let rejected: Int
        }

        public let id: UUID
        public let trigger: ServerValue<Trigger>
        public let tier: ServerValue<Tier>?
        public let status: ServerValue<Status>
        public let startedAt: Instant
        public let finishedAt: Instant?
        public let areas: [AreaCounts]
        public let error: String?

        private enum CodingKeys: String, CodingKey {
            case id, trigger, tier, status, areas, error
            case startedAt = "started_at"
            case finishedAt = "finished_at"
        }
    }

    /// Which Garmin data this integration can provide.
    public struct Metrics: Sendable, Equatable, Decodable {
        public struct Unavailable: Sendable, Equatable, Decodable {
            public let name: String
            public let reason: String
        }

        public let available: [String]
        public let unavailable: [Unavailable]
    }

    public let timezone: String
    public let today: CalendarDate
    public let garmin: Garmin
    public let mynetdiary: MyNetDiary
    /// The last 10 Garmin runs, newest first.
    public let runs: [Run]
    public let metrics: Metrics
}
