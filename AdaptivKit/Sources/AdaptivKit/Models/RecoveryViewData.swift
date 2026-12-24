import Foundation

/// The windows Recovery offers, in days ending today.
public enum RecoveryRange: Int, Sendable, CaseIterable, Hashable {
    case week = 7
    case month = 30
    case quarter = 90
}

public enum WellnessUnit: String, Hashable, Sendable {
    case bpm, ms, s, min
    case percent = "%"
    case brpm, count
}

/// The metric keys of `WellnessRow`, all from Garmin.
public enum WellnessMetric: String, Sendable, CaseIterable {
    case sleepScore = "sleep.score"
    case sleepScoreQualifier = "sleep.score_qualifier"
    case hrvOvernightAvg = "hrv.overnight_avg"
    case hrvWeeklyAvg = "hrv.weekly_avg"
    case hrv5minHigh = "hrv.5min_high"
    case hrvBaselineLowUpper = "hrv.baseline_low_upper"
    case hrvBaselineBalancedLow = "hrv.baseline_balanced_low"
    case hrvBaselineBalancedUpper = "hrv.baseline_balanced_upper"
    case hrvStatus = "hrv.status"
    case restingHeartRate = "rhr.daily"
    case bodyBatteryAtWake = "body_battery.at_wake"
    case bodyBatteryHigh = "body_battery.high"
    case bodyBatteryLow = "body_battery.low"
    case stressAvg = "stress.avg"
    case respirationAvg = "respiration.avg"
}

/// Garmin's sleep record. Durations are seconds; nil is unknown, never 0.
public struct SleepRow: Sendable, Equatable, Identifiable, Decodable {
    public struct Extras: Sendable, Equatable, Decodable {
        /// Local minus UTC when the night started and ended.
        public let utcOffsetStartMin: Int?
        public let utcOffsetEndMin: Int?
        /// Garmin's texts.
        public let sleepWindowConfirmationType: String?
        public let sleepScoreFeedback: String?

        private enum CodingKeys: String, CodingKey {
            case sleepWindowConfirmationType, sleepScoreFeedback
            case utcOffsetStartMin = "utc_offset_start_min"
            case utcOffsetEndMin = "utc_offset_end_min"
        }
    }

    public let id: UUID
    public let provider: String
    public let rawRecordId: UUID
    /// The wake-up date.
    public let calendarDate: CalendarDate
    public let sleepStart: Instant?
    public let sleepEnd: Instant?
    public let totalSleepS: Double?
    public let deepS: Double?
    public let lightS: Double?
    public let remS: Double?
    public let awakeS: Double?
    public let unmeasurableS: Double?
    public let napS: Double?
    /// Garmin's score, 0 to 100.
    public let sourceSleepScore: Double?
    public let extraMetrics: Extras
    public let createdAt: Instant
    public let updatedAt: Instant

    private enum CodingKeys: String, CodingKey {
        case id, provider
        case rawRecordId = "raw_record_id"
        case calendarDate = "calendar_date"
        case sleepStart = "sleep_start"
        case sleepEnd = "sleep_end"
        case totalSleepS = "total_sleep_s"
        case deepS = "deep_s"
        case lightS = "light_s"
        case remS = "rem_s"
        case awakeS = "awake_s"
        case unmeasurableS = "unmeasurable_s"
        case napS = "nap_s"
        case sourceSleepScore = "source_sleep_score"
        case extraMetrics = "extra_metrics"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

/// One metric of one day. Exactly one of `value` and `valueText` is set.
public struct WellnessRow: Sendable, Equatable, Decodable {
    public let metricKey: String
    public let calendarDate: CalendarDate
    public let value: Double?
    public let valueText: String?
    public let unit: ServerValue<WellnessUnit>?

    private enum CodingKeys: String, CodingKey {
        case value, unit
        case metricKey = "metric_key"
        case calendarDate = "calendar_date"
        case valueText = "value_text"
    }
}

/// `GET /v1/views/recovery` (`RecoveryView` in api.md): health metrics only, so it may be stored.
public struct RecoveryViewData: Sendable, Equatable, Decodable {
    public let range: Int
    public let from: CalendarDate
    public let to: CalendarDate
    /// The newest night, whether or not it is inside the window.
    public let latestSleep: SleepRow?
    /// Newest value of each metric, by key; a metric without data is absent.
    public let latest: [String: WellnessRow]
    /// Nights in the window, oldest first.
    public let sleeps: [SleepRow]
    /// Trend metrics in the window, by date; a missing day has no row.
    public let rows: [WellnessRow]

    public func latest(_ metric: WellnessMetric) -> WellnessRow? { latest[metric.rawValue] }
}

/// `GET /v1/views/recovery/garmin`: training load per day.
///
/// Garmin activity data, so never a `CacheableView` (rule P34-2).
public struct RecoveryGarminViewData: Sendable, Equatable, Decodable {
    public struct Day: Sendable, Equatable, Decodable {
        public let date: CalendarDate
        /// Summed Garmin training load; nil is none.
        public let value: Double?
        /// Activities that day.
        public let count: Int
    }

    public let range: Int
    public let from: CalendarDate
    public let to: CalendarDate
    public let load: [Day]
}
