import SwiftUI

/// The drawn icons of the design, in `Icons.xcassets`. They take the foreground colour.
enum Icon: String, CaseIterable {
    case sportLifting = "sport-lifting"
    case sportRun = "sport-run"
    case sportSwim = "sport-swim"
    case sportBike = "sport-bike"
    case sportOther = "sport-other"
    case navHome = "nav-home"
    case navCalendar = "nav-calendar"
    case navWorkouts = "nav-workouts"
    case more
    case bell
    case play
    case pause
    case chevronRight = "chevron-right"
    case chevronLeft = "chevron-left"
    case chevronDown = "chevron-down"
    case chevronUp = "chevron-up"
    case close
    case plus
    case minus
    case check
    case search
    case camera
    case setYou = "set-you"
    case setUnits = "set-units"
    case setNumbers = "set-numbers"
    case setCoach = "set-coach"
    case setNotifications = "set-notifications"
    case setConnections = "set-connections"
    case setAppearance = "set-appearance"
    case download
    case week
    case history
    case target
}

extension Icon {
    /// The icon at a size that follows the text size.
    func view(_ size: CGFloat = 24) -> some View { IconView(icon: self, size: size) }
}

private struct IconView: View {
    let icon: Icon
    @ScaledMetric private var size: CGFloat

    init(icon: Icon, size: CGFloat) {
        self.icon = icon
        _size = ScaledMetric(wrappedValue: size)
    }

    var body: some View {
        Image(icon.rawValue)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
