/// Identifiers that the UI tests look up. Keep this file free of imports so a test target can include it.
enum AccessibilityID {
    static let signInEmail = "signIn.email"
    static let signInPassword = "signIn.password"
    static let signInButton = "signIn.button"
    static let signInError = "signIn.error"

    static let tabHome = "tab.home"
    static let tabCalendar = "tab.calendar"
    static let tabGoals = "tab.goals"
    static let tabMore = "tab.more"

    /// `name` is the raw value of the More destination, for example `more.history`.
    static func moreRow(_ name: String) -> String { "more.\(name)" }

    static let signOut = "more.signOut"
    static let profileCard = "more.profile"
    static let errorRetry = "error.retry"
}
