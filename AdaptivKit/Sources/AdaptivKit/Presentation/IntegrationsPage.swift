import Foundation

// The web app's Integrations page: its words and what each card says.

public enum IntegrationsText {
    public static let title = "Integrations"
    public static let subtitle = "Garmin activity, sleep and recovery import; MyNetDiary weight."
    public static let loadFailed = "Could not load integration status."
    public static let garminTitle = "Garmin Personal API"
    public static let myNetDiaryTitle = "MyNetDiary"
    public static let myNetDiaryNote = "Weight only. Read weekly with the review."
    public static let myNetDiaryNotConfigured =
        "MyNetDiary is not configured on the server (MYNETDIARY_USERNAME and MYNETDIARY_PASSWORD)."
    public static let garminNotConfigured =
        "Garmin is not configured on the server (GARMIN_API_KEY and GARMIN_OWNER_USER_ID)."
    public static let notOwner = "Only the account that owns the Garmin API key can sync."
    public static let recentSyncs = "Recent syncs"
    public static let noSyncs = "No syncs yet"
    public static let availableTitle = "Available metrics"
    public static let unavailableTitle = "Unavailable metrics"
    public static let never = "Never"
    public static let noChanges = "No changes"

    public static let syncNow = "Sync now"
    public static let retrySync = "Retry"
    public static let syncing = "Syncing… this can take up to a minute"

    public static let keyLabel = "Key expires on"
    public static let keyHelp =
        "Garmin shows this date when you create the key; update it when you rotate the key."
    public static let keyNotSet = "Not set"
    public static let keySet = "Set date"
    public static let keyClear = "Clear"
    public static let save = "Save"
    public static let saving = "Saving…"

    private static let rotate =
        "Create a new key in Garmin Connect, update GARMIN_API_KEY, then set the new date here."

    /// "Dec 21, 8:20 AM (America/New_York)". A timezone this device does not know is shown in UTC, and
    /// says so.
    public static func time(_ instant: Instant?, timeZone: String) -> String {
        guard let instant else { return never }
        let zone = TimeZone(identifier: timeZone)
        let name = zone == nil ? "UTC" : timeZone
        let wall = DateText.wallClock(instant.date, in: zone ?? .gmt)
        let day = CivilTime.date(epochDays: wall.epochDays)
        let clock = TimeFormat.split12(hour: wall.hour, minute: wall.minute).text
        return "\(DateText.usMonths[day.month - 1]) \(day.day), \(clock) (\(name))"
    }

    /// A moment in a few words: the time today, the weekday within the last week, else the date.
    public static func brief(_ instant: Instant, timeZone: String, now: Date) -> String {
        let zone = TimeZone(identifier: timeZone) ?? .gmt
        let wall = DateText.wallClock(instant.date, in: zone)
        let today = DateText.wallClock(now, in: zone).epochDays
        if wall.epochDays == today { return TimeFormat.split12(hour: wall.hour, minute: wall.minute).text }
        let day = CivilTime.date(epochDays: wall.epochDays)
        let date = CalendarDate(year: day.year, month: day.month, day: day.day)
        if let date, (1..<7).contains(today - wall.epochDays) { return DateText.weekdays[date.weekday] }
        return "\(DateText.usMonths[day.month - 1]) \(day.day)"
    }

    /// When the next sync is due, or how long the server is backing off.
    public static func schedule(backoffUntil: Instant?, dailyHour: Int, timeZone: String, now: Date) -> String {
        if let backoffUntil, backoffUntil.date > now {
            return "Backing off until \(time(backoffUntil, timeZone: timeZone))"
        }
        return "Next full sync after \(CivilTime.pad(dailyHour, 2)):00 (\(timeZone))"
    }

    /// What is said under the Garmin card about the key. An auth error is already the card's action.
    public static func keyMessage(
        _ state: ServerValue<IntegrationsViewData.Garmin.KeyExpiry.State>, daysLeft: Int?, expiresOn: CalendarDate?
    ) -> String? {
        let date = expiresOn.map { "\(DateText.usMonths[$0.month - 1]) \($0.day)" } ?? ""
        switch state.value {
        case .authError, .ok: return nil
        case .expired: return "Your Garmin API key expired on \(date). \(rotate)"
        case .soon:
            let when: String
            switch daysLeft {
            case 0?: when = "expires today"
            case 1?: when = "expires in 1 day"
            case let days?: when = "expires in \(days) days"
            case nil: when = "expires soon"
            }
            return "Your Garmin API key \(when) (\(date)). \(rotate)"
        case .unknown: return "Add the key's expiry date so Adaptiv can remind you before it expires."
        case nil: return "Key status: \(state.rawValue)"
        }
    }

    /// One line per area that read anything.
    public static func counts(_ areas: [IntegrationsViewData.Run.AreaCounts]) -> String {
        let parts = areas.filter { $0.read > 0 }.map { area in
            let outcomes = [
                (area.inserted, "new"), (area.updated, "updated"), (area.unchanged, "unchanged"),
                (area.empty, "no data"), (area.rejected, "rejected"),
            ]
            let words = ["Read \(area.read)"] + outcomes.filter { $0.0 > 0 }.map { "\($0.1) \($0.0)" }
            return "\(area.label): \(words.joined(separator: " · "))"
        }
        return parts.isEmpty ? noChanges : parts.joined(separator: " | ")
    }

    /// Nil for no tier and for one this build does not know, as the web app.
    public static func tier(_ tier: ServerValue<IntegrationsViewData.Run.Tier>?) -> String? {
        switch tier?.value {
        case .fast: "Fast"
        case .hourly: "Hourly"
        case .daily: "Daily"
        case nil: nil
        }
    }
}

/// What the page shows of an answer, at a time.
public struct IntegrationsPage: Sendable, Equatable {
    public enum Tone: Sendable, Equatable {
        case neutral, good, bad
    }

    public struct Status: Sendable, Equatable {
        /// "OK", not "Status: OK".
        public let label: String
        public let tone: Tone

        public var text: String { "Status: \(label)" }
    }

    public struct Line: Sendable, Equatable, Identifiable {
        public let label: String
        public let value: String
        public var isDanger = false

        public var id: String { label }
    }

    public struct KeyNote: Sendable, Equatable {
        public let text: String
        /// Soon or expired.
        public let isDanger: Bool
    }

    public struct Run: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let status: String
        public let tone: Tone
        /// The trigger, and the tier if it is known.
        public let kind: String
        public let time: String
        public let counts: String
        public let error: String?
    }

    public struct Garmin: Sendable, Equatable {
        public let status: Status
        /// For the row on the Connections page: "Synced 7:42 AM", or the status.
        public let summary: String
        public let action: String?
        public let lines: [Line]
        /// The key date and the sync button are shown.
        public let canSync: Bool
        /// The last run did not succeed.
        public let retry: Bool
        public let keyNote: KeyNote?
        /// Why this account cannot sync.
        public let blockedReason: String?
    }

    public struct MyNetDiary: Sendable, Equatable {
        public let status: Status
        /// "Weight read Sun", or the status.
        public let summary: String
        public let action: String?
        public let lines: [Line]
        public let note: String?
    }

    public let garmin: Garmin
    public let myNetDiary: MyNetDiary
    public let runs: [Run]
    public let available: [String]
    public let unavailable: [String]

    public init(_ view: IntegrationsViewData, now: Date) {
        let zone = view.timezone
        let source = view.garmin
        var lines = [
            Line(label: "Last attempt", value: IntegrationsText.time(source.lastAttemptAt, timeZone: zone)),
            Line(label: "Last success", value: IntegrationsText.time(source.lastSuccessAt, timeZone: zone)),
            Line(
                label: "Schedule",
                value: IntegrationsText.schedule(
                    backoffUntil: source.backoffUntil, dailyHour: source.dailySyncHour, timeZone: zone, now: now)),
        ]
        if let error = source.lastError, !error.isEmpty, error != source.action {
            lines.append(Line(label: "Last error", value: error, isDanger: true))
        }
        let reason: String? = source.sync.reason.map { reason in
            switch reason.value {
            case .notConfigured: IntegrationsText.garminNotConfigured
            case .notOwner: IntegrationsText.notOwner
            case nil: "Sync is not available (\(reason.rawValue))."
            }
        }
        let note = IntegrationsText.keyMessage(
            source.keyExpiry.state, daysLeft: source.keyExpiry.daysLeft, expiresOn: source.keyExpiresOn
        ).map { text in
            let state = source.keyExpiry.state.value
            return KeyNote(text: text, isDanger: state == .soon || state == .expired)
        }
        garmin = Garmin(
            status: Self.status(source.status, keyProblem: "Key problem", never: "Never synced"),
            summary: Self.summary(
                "Synced", of: source.status, at: source.lastSuccessAt,
                else: Self.status(source.status, keyProblem: "Key problem", never: "Never synced"),
                timeZone: zone, now: now),
            action: source.action, lines: lines, canSync: source.sync.allowed, retry: source.sync.retry,
            keyNote: source.sync.allowed ? note : nil,
            blockedReason: source.sync.allowed ? nil : reason)

        let diary = view.mynetdiary
        myNetDiary = MyNetDiary(
            status: Self.status(diary.status, keyProblem: "Sign-in problem", never: "Never read"),
            summary: Self.summary(
                "Weight read", of: diary.status, at: diary.lastSuccessAt,
                else: Self.status(diary.status, keyProblem: "Sign-in problem", never: "Never read"),
                timeZone: zone, now: now),
            action: diary.action,
            lines: [
                Line(label: "Last read", value: IntegrationsText.time(diary.lastSuccessAt, timeZone: zone)),
                Line(label: "Last attempt", value: IntegrationsText.time(diary.lastAttemptAt, timeZone: zone)),
            ],
            note: diary.configured ? nil : IntegrationsText.myNetDiaryNotConfigured)

        runs = view.runs.map { run in
            let tone: Tone =
                switch run.status.value {
                case .succeeded: .good
                case .failed: .bad
                case .running, .partial, nil: .neutral
                }
            let kind = [run.trigger.rawValue, IntegrationsText.tier(run.tier)].compactMap { $0 }
                .joined(separator: " · ")
            let raw = run.status.rawValue
            return Run(
                id: run.id, status: raw.prefix(1).uppercased() + raw.dropFirst(), tone: tone, kind: kind,
                time: IntegrationsText.time(run.startedAt, timeZone: zone),
                counts: IntegrationsText.counts(run.areas),
                error: run.error.flatMap { $0.isEmpty ? nil : $0 })
        }
        available = view.metrics.available
        unavailable = view.metrics.unavailable.map { "\($0.name): \($0.reason)" }
    }

    private static func summary(
        _ words: String, of value: ServerValue<IntegrationsViewData.SyncStatus>?, at last: Instant?,
        else status: Status, timeZone: String, now: Date
    ) -> String {
        guard value?.value == .ok, let last else { return status.label }
        return "\(words) \(IntegrationsText.brief(last, timeZone: timeZone, now: now))"
    }

    /// A status this build does not know reads as the web app's default: never synced.
    private static func status(
        _ status: ServerValue<IntegrationsViewData.SyncStatus>?, keyProblem: String, never: String
    ) -> Status {
        switch status?.value {
        case .ok: Status(label: "OK", tone: .good)
        case .error: Status(label: "Error", tone: .bad)
        case .authError: Status(label: keyProblem, tone: .bad)
        case .neverSynced, nil: Status(label: never, tone: .neutral)
        }
    }
}
