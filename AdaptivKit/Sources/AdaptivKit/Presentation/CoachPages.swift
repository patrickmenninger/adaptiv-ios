import Foundation

// The Coach page, the list of weekly reviews and one review: the web app's `coach-client.tsx`,
// `proposal-list.tsx`, `report-body.tsx`, `recommendation-list.tsx` and `recommendations.ts`.

/// "Covers … to … · written … (timezone)" and the cursor for older reviews.
public enum CoachReportText {
    public static func covers(
        from: CalendarDate, to: CalendarDate, generatedAt: Instant, timeZone: String
    ) -> String {
        let covered = "Covers \(day(from)) to \(day(to))"
        guard let written = DateText.today(in: timeZone, now: generatedAt.date) else { return covered }
        return "\(covered) · written \(day(written)) (\(timeZone))"
    }

    /// The web app's `encodeReportCursor`: base64url of "generated_at|id".
    public static func cursor(generatedAt: String, id: UUID) -> String {
        Data("\(generatedAt)|\(id.wire)".utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func day(_ date: CalendarDate) -> String { DateText.formatCalendarDate(date.description) }
}

/// One weekly review in a list.
public struct CoachReviewRow: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let covers: String
    /// Nil when the review has none.
    public let summary: String?

    public init(_ row: ReportRow, timeZone: String) {
        id = row.id
        covers = CoachReportText.covers(
            from: row.dataWindowStart, to: row.dataWindowEnd, generatedAt: row.generatedAt, timeZone: timeZone)
        summary = row.summary.isEmpty ? nil : row.summary
    }
}

extension PagedListTexts {
    public static let coachReviews = PagedListTexts(
        emptyTitle: "No reviews yet", emptyHint: "A weekly review from your coach will appear here.",
        noOlderTitle: "No older reviews", older: "Older reviews", newest: "Newest reviews")
}

/// The coach's notes of one review, most important first, with the eating ones apart.
public struct CoachRecommendations: Sendable, Equatable {
    public enum Link: Sendable, Equatable {
        case workout(UUID)
        case session(UUID)

        public var title: String {
            switch self {
            case .workout: "View the workout"
            case .session: "View the session"
            }
        }
    }

    public struct Card: Sendable, Equatable, Identifiable {
        public let id: UUID
        /// "info", "caution" or "important"; an unknown one looks like info.
        public let style: Severity
        public let label: String
        /// Beside the label; colour alone never says it.
        public let glyph: String
        public let date: String?
        public let title: String
        public let body: String
        public let link: Link?
    }

    public static let title = "Recommendations"
    public static let noneText = "This review has no recommendations."
    public static let eatingTitle = "Eating"

    public let other: [Card]
    public let eating: [Card]

    public var isEmpty: Bool { other.isEmpty && eating.isEmpty }

    public init(_ items: [Recommendation]) {
        other = Self.sorted(items.filter { $0.topic.value != .nutrition }).map(Self.card)
        eating = Self.sorted(items.filter { $0.topic.value == .nutrition }).map(Self.card)
    }

    /// By severity, unknown last; then by date, undated last; then as received.
    static func sorted(_ items: [Recommendation]) -> [Recommendation] {
        items.enumerated()
            .sorted { a, b in
                let first = rank(a.element.severity)
                let second = rank(b.element.severity)
                if first != second { return first > second }
                let dates = (a.element.date?.description ?? "9999-99-99", b.element.date?.description ?? "9999-99-99")
                if dates.0 != dates.1 { return dates.0 < dates.1 }
                return a.offset < b.offset
            }
            .map(\.element)
    }

    private static func rank(_ severity: ServerValue<Severity>) -> Int {
        switch severity.value {
        case .info: 0
        case .caution: 1
        case .important: 2
        case nil: -1
        }
    }

    private static func card(_ item: Recommendation) -> Card {
        let style = item.severity.value ?? .info
        let label: String
        let glyph: String
        switch style {
        case .info: (label, glyph) = ("Info", "i")
        case .caution: (label, glyph) = ("Caution", "!")
        case .important: (label, glyph) = ("Important", "!!")
        }
        return Card(
            id: item.id, style: style, label: item.severity.value == nil ? item.severity.rawValue : label,
            glyph: glyph, date: item.date.map { DateText.formatCalendarDate($0.description) }, title: item.title,
            body: item.body,
            link: item.plannedWorkoutId.map(Link.workout) ?? item.sessionId.map(Link.session))
    }
}

/// `GET /v1/views/coach/reports/:id` as the page shows it.
public struct CoachReportPage: Sendable, Equatable {
    public static let title = "Coach review"
    public static let subtitle = "A weekly review from your coach."
    public static let heading = "Review"
    public static let fullReportTitle = "Full report"

    public let covers: String
    public let summary: String
    /// Empty when the review has no full text.
    public let blocks: [MarkdownBlock]
    public let recommendations: CoachRecommendations

    public init(_ view: ReportViewData) {
        let report = view.report
        covers = CoachReportText.covers(
            from: report.dataWindowStart, to: report.dataWindowEnd, generatedAt: report.generatedAt,
            timeZone: view.timezone)
        summary = report.summary
        blocks = ReportMarkdown.parse(report.bodyMd)
        recommendations = CoachRecommendations(view.recommendations)
    }
}

/// The pending changes, as the More tab, its Coach row and Home say them.
public enum CoachPending {
    public static func text(_ count: Int) -> String {
        count == 1 ? "1 proposed change is waiting for you" : "\(count) proposed changes are waiting for you"
    }
}

/// The Coach page.
public struct CoachPage: Sendable, Equatable {
    /// Why weekly coaching is paused.
    public struct Status: Sendable, Equatable {
        public enum Target: Sendable, Equatable {
            case settings, goals
            case goal(UUID)
        }

        public struct Link: Sendable, Equatable {
            public let title: String
            public let target: Target
        }

        /// Nil for a reason this build does not know; the heading still says it is paused.
        public let text: String?
        public let link: Link?
    }

    public struct Pending: Sendable, Equatable, Identifiable {
        public let id: UUID
        public let title: String
        public let classification: String
        public let isMinor: Bool
        public let subject: String
        public let blocked: String?
        public let rationale: String
        public let linkTitle: String
        public let target: CoachProposalTarget
    }

    public struct Decided: Sendable, Equatable, Identifiable {
        public struct Workout: Sendable, Equatable, Identifiable {
            public let id: UUID
            public let title: String
        }

        public let id: UUID
        public let title: String
        public let classification: String
        public let isMinor: Bool
        public let status: String
        /// "· 23 Dec 2026, 2:10 AM".
        public let time: String?
        public let subject: String
        public let note: String?
        public let target: CoachProposalTarget
        /// Those it was about, created or revised: five at most.
        public let workouts: [Workout]
    }

    public struct Latest: Sendable, Equatable {
        public let reportID: UUID?
        public let covers: String
        public let summary: String
        public let recommendations: CoachRecommendations
    }

    public static let title = "Coach"
    public static let subtitle = "Weekly reviews and proposed plan changes."
    public static let pausedTitle = "Weekly coaching is paused"
    public static let pendingTitle = "Proposed changes"
    public static let noPendingText = "No changes are waiting for you."
    public static let latestTitle = "Latest review"
    public static let fullReportLink = "Read the full report"
    public static let noLatestText = "No coach notes yet. A weekly review from your coach will appear here."
    public static let earlierTitle = "Earlier reviews"
    public static let olderLink = "Older reviews"
    public static let historyTitle = "History"
    public static let noHistoryText = "Decided proposals will be listed here."
    public static let detailsLink = "Details"
    public static let memoryLink = "What your coach knows about you"
    public static let footnote = "Notes are advice from your coach, not medical advice."

    /// Nil when a review is due or this week's is done.
    public let status: Status?
    public let pending: [Pending]
    public let latest: Latest?
    public let earlier: [CoachReviewRow]
    /// Where the list of older reviews starts; nil when there are none.
    public let olderCursor: String?
    public let decided: [Decided]

    public init(_ view: CoachViewData) {
        status = Self.status(view)
        pending = view.pending.map { Self.pending($0, view: view) }
        latest = view.latest.map { latest in
            let report = latest.report
            return Latest(
                reportID: report.id,
                covers: CoachReportText.covers(
                    from: report.dataWindowStart, to: report.dataWindowEnd, generatedAt: report.generatedAt,
                    timeZone: view.timezone),
                summary: report.summary, recommendations: CoachRecommendations(latest.recommendations))
        }
        let rows = view.earlier ?? []
        earlier = rows.map { CoachReviewRow($0, timeZone: view.timezone) }
        olderCursor =
            view.hasMoreEarlier == true
            ? rows.last.map { CoachReportText.cursor(generatedAt: $0.generatedAtText, id: $0.id) } : nil
        decided = view.decided.map { Self.decided($0, view: view) }
    }

    private static func status(_ view: CoachViewData) -> Status? {
        guard let reason = view.weeklyReason, reason.value != .alreadyReviewed else { return nil }
        let value = reason.value
        if value == .noActivePlan || value == .noPrimaryGoal, let other = view.otherActivePlan {
            return Status(
                text: "Your active plan is on \(other.goalName), which is not your primary goal. "
                    + "Weekly reviews run only for your primary goal's plan.",
                link: .init(title: "Make \(other.goalName) primary again", target: .goal(other.goalId)))
        }
        switch value {
        case .notEnabled:
            return Status(
                text: "Weekly AI review is off.", link: .init(title: "Turn it on in Settings", target: .settings))
        case .noPrimaryGoal:
            return Status(
                text: "No primary goal. Weekly reviews run only for an active plan on your primary goal.",
                link: .init(title: "Choose a primary goal", target: .goals))
        case .noActivePlan:
            let name = view.primary.map { ", \($0.name)," } ?? ""
            return Status(
                text: "No active plan. Weekly reviews run only while your primary goal\(name) has an accepted plan.",
                link: view.primary.map { .init(title: "Create a plan on the goal page", target: .goal($0.id)) })
        case .noPlannedAhead:
            return Status(text: "Nothing is planned in the next two weeks.", link: nil)
        case .nothingToReview:
            return Status(
                text: "Nothing was planned or done in the last 7 days, so there is nothing to review yet.", link: nil)
        case .alreadyReviewed, nil:
            return Status(text: nil, link: nil)
        }
    }

    private static func pending(_ row: CoachViewData.ProposalRow, view: CoachViewData) -> Pending {
        let type = row.changeType.rawValue
        let isNewPlan = type == "new_plan"
        let reason = isNewPlan ? nil : view.blocked[row.id].flatMap { $0.isEmpty ? nil : $0 }
        let isMinor = row.classification.value == .minor
        let target = CoachProposalText.target(id: row.id, changeType: type, payload: row.payload)
        return Pending(
            id: row.id, title: CoachProposalText.changeTypeLabel(type), classification: isMinor ? "Minor" : "Major",
            isMinor: isMinor, subject: subject(row, view: view),
            blocked: reason.map { "Can't be approved: \($0). You can reject it." }, rationale: row.rationale,
            linkTitle: isNewPlan ? "Review the plan" : reason != nil ? "Review and reject" : "Review this change",
            target: target)
    }

    private static func decided(_ row: CoachViewData.ProposalRow, view: CoachViewData) -> Decided {
        let type = row.changeType.rawValue
        let isMinor = row.classification.value == .minor
        var seen: Set<String> = []
        let ids =
            CoachProposalText.targets(payload: row.payload, target: row.targetPlannedWorkoutId)
            + (view.audited[row.id] ?? []).map(\.wire)
        let workouts = ids.filter { seen.insert($0).inserted }
            .compactMap { id -> Decided.Workout? in
                guard let head = CoachProposalText.head(id, in: view.heads), let key = UUID(uuidString: id) else {
                    return nil
                }
                let date = DateText.formatCalendarDate(head.scheduledDate.description)
                return Decided.Workout(id: key, title: "\(head.title) · \(date)")
            }
        return Decided(
            id: row.id, title: CoachProposalText.changeTypeLabel(type),
            classification: isMinor ? "Minor" : "Major", isMinor: isMinor,
            status: CoachProposalText.statusLabel(row.status.rawValue),
            time: row.decidedAt.flatMap { TimeFormat.mediumDateTime12($0.date, timeZone: view.timezone) }
                .map { "· \($0)" },
            subject: subject(row, view: view),
            note: row.decisionNote.flatMap { $0.isEmpty ? nil : "Note: \($0)" },
            target: CoachProposalText.target(id: row.id, changeType: type, payload: row.payload),
            workouts: Array(workouts.prefix(5)))
    }

    private static func subject(_ row: CoachViewData.ProposalRow, view: CoachViewData) -> String {
        CoachProposalText.subject(
            changeType: row.changeType.rawValue, payload: row.payload,
            targets: CoachProposalText.targets(payload: row.payload, target: row.targetPlannedWorkoutId),
            heads: view.heads)
    }
}
