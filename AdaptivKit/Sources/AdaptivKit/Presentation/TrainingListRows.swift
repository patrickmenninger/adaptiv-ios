import Foundation

/// What a page of a list shows. Ports the branches of `history-client.tsx` and `activities/page.tsx`.
public enum ListPageContent: Sendable, Equatable {
    /// Nothing at all yet.
    case empty
    /// An older page with nothing on it; it leads back to the newest.
    case noOlder
    case rows

    public init(rowCount: Int, isOlderPage: Bool) {
        self = rowCount > 0 ? .rows : isOlderPage ? .noOlder : .empty
    }
}

/// The wording of a paged list.
public struct PagedListTexts: Sendable, Equatable {
    public let emptyTitle: String
    public let emptyHint: String
    public let noOlderTitle: String
    public let older: String
    public let newest: String

    public static let history = PagedListTexts(
        emptyTitle: "No workout history yet",
        emptyHint: "Finished workouts will appear here once you start logging.",
        noOlderTitle: "No older workouts", older: "Older workouts", newest: "Newest workouts")

    public static let activities = PagedListTexts(
        emptyTitle: "No Garmin activities yet", emptyHint: "Activities appear here after a Garmin sync.",
        noOlderTitle: "No older activities", older: "Older activities", newest: "Newest activities")

    public static func historyFooter(timeZone: String) -> String {
        "Dates shown in \(timeZone)."
    }

    public static func activitiesFooter(timeZone: String) -> String {
        "Times shown in \(timeZone). Source: Garmin."
    }
}

/// A finished session as a row. Missing values are left out.
public struct HistoryRowSummary: Sendable, Equatable {
    public struct Chip: Sendable, Equatable, Hashable {
        public enum Tone: Sendable, Equatable, Hashable {
            /// The colour of the workout type.
            case type
            case neutral, success, warning
        }

        public let text: String
        public let tone: Tone
    }

    /// "strength", or the cardio sport.
    public let type: String
    public let title: String
    /// Date and time, and the active duration. Nil if neither can be said.
    public let when: String?
    public let detail: String
    /// "Garmin: ..." of the linked activity; nil with nothing to show.
    public let garmin: String?
    public let chips: [Chip]

    public init(
        _ row: HistoryViewData.Row, link: LinkedActivity?, timeZone: String, unit: DistanceUnit, now: Date = Date()
    ) {
        type = HistoryText.workoutType(kind: row.kind, sport: row.sport)
        title = HistoryText.title(row)
        let times = [
            DateText.formatDateTime(row.startedAt.date, timeZone: timeZone, now: now),
            row.activeDurationS.map(SessionClock.clock),
        ].compactMap { $0 }
        when = times.isEmpty ? nil : times.joined(separator: " · ")
        var detail = HistoryText.summaryLine(row, unit)
        if row.deviationCount > 0 { detail += " · \(HistoryText.plural(row.deviationCount, "change"))" }
        self.detail = detail
        let parts = link.map { HistoryText.garminSummary($0.activity, unit) } ?? []
        garmin = parts.isEmpty ? nil : "Garmin: \(parts.joined(separator: " · "))"
        var chips = [Chip(text: row.kind == .known(.strength) ? "Strength" : "Cardio", tone: .type)]
        if row.source == .known(.garmin) { chips.append(Chip(text: "Garmin", tone: .neutral)) }
        let tone: Chip.Tone =
            switch row.status {
            case .known(.completed): .success
            case .known(.incomplete): .warning
            default: .neutral
            }
        chips.append(Chip(text: HomeText.statusLabel(row.status.rawValue), tone: tone))
        self.chips = chips
    }

    /// The whole row as one spoken sentence.
    public var accessibilityLabel: String {
        spoken([title, when, detail, garmin] + chips.map(\.text))
    }
}

/// An imported Garmin activity as a row. Missing values are left out.
public struct ActivityRowSummary: Sendable, Equatable {
    /// The app's workout type of Garmin's sport.
    public let type: String
    public let title: String
    /// Sport, and date and time.
    public let subtitle: String
    /// Distance, duration and heart rate; nil with none of them.
    public let stats: String?

    public init(_ row: ActivitiesViewData.Row, timeZone: String, unit: DistanceUnit, now: Date = Date()) {
        type = ActivityText.workoutType(row.sport)
        let sport = ActivityText.sportLabel(row.sport)
        title = row.name ?? sport
        subtitle = [sport, DateText.formatDateTime(row.startTime.date, timeZone: timeZone, now: now)]
            .compactMap { $0 }.joined(separator: " · ")
        var parts: [String] = []
        // Garmin gives 0 for activities without a distance.
        if let distance = row.distanceM, distance != 0 {
            parts.append(
                ActivityFormat.formatActivityDistance(JSNumber.round(distance), typeKey: row.sport, unit))
        }
        if let duration = row.durationS { parts.append(DurationText.format(seconds: JSNumber.round(duration))) }
        if let heartRate = row.avgHrBpm { parts.append("\(JSNumber.string(JSNumber.round(heartRate))) bpm avg") }
        stats = parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    public var accessibilityLabel: String {
        spoken([title, subtitle, stats])
    }
}

private func spoken(_ lines: [String?]) -> String {
    lines.compactMap { $0 }.joined(separator: ", ").replacingOccurrences(of: " · ", with: ", ")
}
