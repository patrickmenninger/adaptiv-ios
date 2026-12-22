import Foundation

/// The text of the profile card.
public struct ProfileSummary: Sendable, Equatable {
    public let name: String
    /// Nil when the name already is the email.
    public let email: String?
    /// "lb · mi · America/New_York": weight unit, distance unit, timezone.
    public let unitsAndTimezone: String

    public init(profile: Profile, email: String) {
        let displayName = (profile.displayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if displayName.isEmpty {
            name = email
            self.email = nil
        } else {
            name = displayName
            self.email = email.isEmpty ? nil : email
        }
        unitsAndTimezone =
            "\(profile.weightUnit.rawValue) · \(profile.distanceUnit.rawValue) · \(profile.timezone)"
    }
}
