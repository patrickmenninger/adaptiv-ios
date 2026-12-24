import Foundation

// The coach sections of the web app's Settings page: its three switches and the coach tokens.

public enum CoachSwitchKind: String, Sendable, Hashable, CaseIterable {
    case weeklyReview, nutrition, autoApply

    /// The switch's short name on the Coach page of the settings.
    public var rowTitle: String {
        switch self {
        case .weeklyReview: "Weekly review"
        case .nutrition: "Share food and weight"
        case .autoApply: "Small changes without asking"
        }
    }

    public var rowSubtitle: String {
        switch self {
        case .weeklyReview: "Looks back and suggests changes"
        case .nutrition: "From MyNetDiary, for the weekly review. Never stored."
        case .autoApply: "Off means you approve every change"
        }
    }

    public var title: String {
        switch self {
        case .weeklyReview: "Weekly AI review"
        case .nutrition: "Share MyNetDiary food and weight with the coach"
        case .autoApply: "Let the coach apply small changes automatically"
        }
    }

    /// The text under the switch, before `bullets`.
    public var help: String {
        switch self {
        case .weeklyReview:
            "Each week the coach reviews your past week and may propose changes to the next two weeks."
        case .nutrition:
            "Your weekly review can use the food you logged in MyNetDiary over the last 7 days and your weight. "
                + "Food is read during the review and never stored."
        case .autoApply:
            "When on, a small change from your coach is applied for you, and you can see it in the history on "
                + "the Coach page. A change counts as small only when all of these are true:"
        }
    }

    public var bullets: [String] {
        guard self == .autoApply else { return [] }
        return [
            "It cuts a workout's volume by at most 20%, or lowers its intensity by at most 10%.",
            "It moves a workout by one day, swaps two workouts in the same week, or swaps an exercise for one in "
                + "the same category.",
            "The workouts are planned, between 1 and 14 days ahead, and unchanged since your coach looked at them.",
        ]
    }

    public var footnote: String? {
        guard self == .autoApply else { return nil }
        return "Everything else needs your approval in the app. Adding, removing or rewriting workouts, extending "
            + "the plan and new plans are never applied automatically. It is off by default."
    }

    /// Turning this on asks first; turning any switch off is immediate.
    public var asksBeforeTurningOn: Bool { self == .autoApply }

    public func value(in profile: Profile) -> Bool {
        switch self {
        case .weeklyReview: profile.coachWeeklyReviewEnabled
        case .nutrition: profile.coachNutritionEnabled
        case .autoApply: profile.coachAutoApplyEnabled
        }
    }

    public func savedText(_ on: Bool) -> String {
        let subject =
            switch self {
            case .weeklyReview: "Weekly AI review is"
            case .nutrition: "Sharing food and weight with the coach is"
            case .autoApply: "Automatic changes are"
            }
        return "\(subject) \(on ? "on" : "off")."
    }
}

/// The line under a switch after it was used.
public struct CoachSwitchNote: Sendable, Equatable {
    public static let confirmTitle = "Turn on automatic small changes?"
    public static let confirmText =
        "Your coach will be able to change your upcoming workouts without asking first, within the limits above."
    public static let confirmLabel = "Yes, turn on"
    public static let cancelLabel = "Cancel"
    public static let failedText = "Could not save the setting. Try again."
    public static let unsentText =
        "The setting was not saved because the server could not be reached. Check your connection and try again."
    public static let unsureText = "Not sure the setting was saved. Check before trying again."

    public let text: String
    public let isError: Bool

    public static func saved(_ kind: CoachSwitchKind, on: Bool) -> Self {
        Self(text: kind.savedText(on), isError: false)
    }

    /// - Parameter read: The profile read again after a lost answer; nil if it could not be read.
    public static func failure(
        _ kind: CoachSwitchKind, wanted: Bool, _ failure: WriteFailure, read: Profile?
    ) -> Self {
        switch failure {
        case .uncertain:
            guard let read else { return Self(text: unsureText, isError: true) }
            return kind.value(in: read) == wanted
                ? saved(kind, on: wanted) : Self(text: failedText, isError: true)
        case .notSent:
            return Self(text: unsentText, isError: true)
        case .refused(let message, _, _):
            return Self(text: message ?? failedText, isError: true)
        case .conflict, .gone, .signedOut:
            return Self(text: failure.userFacingError.message, isError: true)
        }
    }
}

extension CoachScope {
    public var label: String {
        switch self {
        case .plansRequests: "Read and claim plan requests"
        case .plansPropose: "Submit plan proposals"
        case .reviewRead: "Read the weekly review context"
        case .reviewPropose: "Submit reviews and change proposals"
        }
    }
}

public enum CoachTokenText {
    public static let heading = "Coach tokens"
    public static let intro =
        "Tokens let your Claude coaching routine read your training context and submit proposals. "
        + "They can never change your plan directly."
    public static let copyNow = "Copy it now. It will not be shown again."
    public static let leaveHint = "It is gone when you leave this page."
    public static let copy = "Copy"
    public static let copied = "Copied. The clipboard forgets it after 2 minutes."
    public static let dismiss = "Dismiss"
    public static let labelTitle = "Label"
    public static let labelPlaceholder = "e.g. Weekly review routine"
    public static let scopesTitle = "Scopes"
    public static let create = "Create token"
    public static let creating = "Creating…"
    public static let empty = "No tokens yet."
    public static let revokedChip = "Revoked"
    public static let revoke = "Revoke"
    public static let createFailed = "Could not create the token. Try again."
    public static let createUnsent =
        "The token was not created because the server could not be reached. Check your connection and try again."
    public static let revokeFailed = "Could not revoke the token. Try again."
    public static let revokeUnsent =
        "The token was not revoked because the server could not be reached. Check your connection and try again."
    public static let revokeUnsure = "Not sure the token was revoked. Check the list before trying again."

    public static func created(_ label: String) -> String {
        "Token \"\(label)\" created. \(copyNow)"
    }

    public static func revokeQuestion(_ label: String) -> String {
        "Revoke \"\(label)\"? Anything using it stops working."
    }

    /// The answer to a create was lost: the token cannot be shown any more.
    public static func createUnsure(_ label: String, listWasRead: Bool) -> String {
        let base =
            "The answer was lost, so the new token cannot be shown. A token labelled \"\(label)\" may exist and "
            + "should be revoked."
        return listWasRead ? base : base + " The list could not be read again."
    }

    /// The web app's fixed format, "2026-12-22 16:22 UTC".
    public static func date(_ instant: Instant) -> String {
        let clock = CivilTime.wallClock(secondsSinceEpoch: instant.date.timeIntervalSince1970)
        let day = CivilTime.date(epochDays: clock.epochDays)
        return "\(CivilTime.pad(day.year, 4))-\(CivilTime.pad(day.month, 2))-\(CivilTime.pad(day.day, 2)) "
            + "\(CivilTime.pad(clock.hour, 2)):\(CivilTime.pad(clock.minute, 2)) UTC"
    }

    /// What a revoke that did not answer with success came to; nil if the token is revoked after all.
    /// - Parameter tokens: The list read again after a lost answer; nil if it could not be read.
    public static func revokeProblem(of failure: WriteFailure, id: UUID, tokens: [CoachToken]?) -> String? {
        switch failure {
        case .notSent: return revokeUnsent
        case .uncertain:
            guard let tokens else { return revokeUnsure }
            return tokens.contains { $0.id == id && $0.revokedAt == nil } ? revokeFailed : nil
        case .refused(let message, _, _): return message ?? revokeFailed
        case .conflict, .gone, .signedOut: return failure.userFacingError.message
        }
    }
}

public enum CoachAccessText {
    public static let title = "Coach access"
    public static let subtitle = "What Claude can read and suggest"

    /// "1 active": the tokens that are not revoked.
    public static func active(_ tokens: [CoachToken]) -> String {
        "\(tokens.filter { $0.revokedAt == nil }.count) active"
    }
}

public struct CoachTokenRow: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let label: String
    public let isRevoked: Bool
    /// The names as sent, so that one this build does not know is shown too.
    public let scopes: String
    public let dates: String

    public init(_ token: CoachToken) {
        id = token.id
        label = token.label
        isRevoked = token.revokedAt != nil
        scopes = token.scopes.map(\.rawValue).joined(separator: ", ")
        var text = "Created \(CoachTokenText.date(token.createdAt)) · "
        text += token.lastUsedAt.map { "Last used \(CoachTokenText.date($0))" } ?? "Never used"
        if let revoked = token.revokedAt { text += " · Revoked \(CoachTokenText.date(revoked))" }
        dates = text
    }
}

/// The form for a new token. Every offered scope starts checked.
public struct CoachTokenForm: Sendable, Equatable {
    public static let labelLimit = 60

    public var label = ""
    public private(set) var unchecked: Set<CoachScope> = []

    public struct Problems: Sendable, Equatable {
        public var label: String?
        public var scopes: String?

        public init(label: String? = nil, scopes: String? = nil) {
            self.label = label
            self.scopes = scopes
        }

        public var isEmpty: Bool { label == nil && scopes == nil }
    }

    public init() {}

    public func isChecked(_ scope: CoachScope) -> Bool { !unchecked.contains(scope) }

    public mutating func toggle(_ scope: CoachScope) {
        if unchecked.remove(scope) == nil { unchecked.insert(scope) }
    }

    /// The web app's `createTokenSchema`.
    /// - Parameter offered: The scopes this build knows of those the server offers.
    public func problems(offered: [CoachScope]) -> Problems {
        var problems = Problems()
        let trimmed = jsTrim(label)
        if trimmed.isEmpty {
            problems.label = "Enter a label"
        } else if trimmed.utf16.count > Self.labelLimit {
            problems.label = "At most \(Self.labelLimit) characters"
        }
        if !offered.contains(where: isChecked) { problems.scopes = "Pick at least one scope" }
        return problems
    }

    /// Nil when there are problems.
    public func body(offered: [CoachScope]) -> CoachTokenBody? {
        guard problems(offered: offered).isEmpty else { return nil }
        return CoachTokenBody(label: jsTrim(label), scopes: offered.filter(isChecked))
    }

    /// The server's refusal: a sentence goes under its field where that can be told. `details` holds one
    /// sentence per field, in the order of `issues`.
    public static func refusal(
        message: String?, details: [String], issues: [APIIssue]
    ) -> (problems: Problems, message: String) {
        var keys: [String] = []
        for issue in issues {
            if case .key(let key) = issue.path.first, !keys.contains(key) { keys.append(key) }
        }
        var problems = Problems()
        if keys.count == details.count {
            for (key, detail) in zip(keys, details) {
                if key == "label" { problems.label = detail }
                if key == "scopes" { problems.scopes = detail }
            }
        }
        let text = message ?? CoachTokenText.createFailed
        if problems.isEmpty && !details.isEmpty {
            return (problems, ([text] + details).joined(separator: " "))
        }
        return (problems, text)
    }
}
