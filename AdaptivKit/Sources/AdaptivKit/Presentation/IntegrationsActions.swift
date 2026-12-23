import Foundation

// What the Integrations page says after its two writes, and the key date's form.

public struct IntegrationsMessage: Sendable, Equatable {
    public let text: String
    public let isError: Bool

    public init(_ text: String, isError: Bool) {
        self.text = text
        self.isError = isError
    }
}

public enum SyncMessages {
    /// The web app's sentence for a request that could not reach the server.
    public static let notStarted =
        "Sync did not start because the server could not be reached. Check your connection and try again."
    public static let unsure =
        "The server's answer was lost. The sync may still be running: look at Recent syncs before trying again."
    static let failed = "Sync failed unexpectedly. Try again."

    /// The web app's `manual_retry` after a run that did not succeed.
    public static func trigger(retry: Bool) -> GarminSyncBody.Trigger {
        retry ? .manualRetry : .manual
    }

    public static func success(_ result: SyncNowResult) -> IntegrationsMessage {
        IntegrationsMessage(result.summary, isError: false)
    }

    /// A sync is never sent again, so a lost answer only says where to look.
    public static func failure(_ error: WriteFailure) -> IntegrationsMessage {
        let text: String =
            switch error {
            case .refused(let message, _, _): message ?? failed
            case .conflict(let message, _): message ?? failed
            case .notSent: notStarted
            case .uncertain: unsure
            case .gone, .signedOut: error.userFacingError.message
            }
        return IntegrationsMessage(text, isError: true)
    }
}

public enum KeyDateMessages {
    public static let saved = IntegrationsMessage("Saved.", isError: false)
    static let notSavedText =
        "The key expiry was not saved because the server could not be reached. Check your connection and try again."
    static let unsureText =
        "The server's answer was lost, so it is not known whether the date was saved. Refresh before trying again."
    static let failedText = "Could not save the date. Try again."

    /// For every failure but a lost answer, which `lost` decides.
    public static func failure(_ error: WriteFailure) -> IntegrationsMessage {
        let text: String =
            switch error {
            case .refused(let message, _, _): message ?? failedText
            case .conflict(let message, _): message ?? failedText
            case .notSent: notSavedText
            case .uncertain: unsureText
            case .gone, .signedOut: error.userFacingError.message
            }
        return IntegrationsMessage(text, isError: true)
    }

    /// The answer was lost and the page's data was read again.
    /// - Parameter read: The stored date; nil if it could not be read.
    public static func lost(wanted: CalendarDate?, read: CalendarDate??) -> IntegrationsMessage {
        guard let read else { return IntegrationsMessage(unsureText, isError: true) }
        return read == wanted ? saved : IntegrationsMessage(failedText, isError: true)
    }
}

/// The key date as picked. It follows the stored date until the user changes it.
public struct KeyDateDraft: Sendable, Equatable {
    public private(set) var stored: CalendarDate?
    /// Nil is no date.
    public private(set) var value: CalendarDate?

    public init() {}

    public var isDirty: Bool { value != stored }

    /// A date read from the server. What the user changed is kept.
    public mutating func receive(_ date: CalendarDate?) {
        if !isDirty { value = date }
        stored = date
    }

    public mutating func set(_ date: CalendarDate?) {
        value = date
    }

    /// The first day the picker offers: today, or the date already shown if that is earlier, so that a
    /// stored past date is shown as it is.
    public func earliest(today: CalendarDate) -> CalendarDate {
        min(today, value ?? today)
    }
}
