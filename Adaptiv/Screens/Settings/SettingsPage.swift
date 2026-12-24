import AdaptivKit
import SwiftUI

/// The pages under the Settings tab that are its own; Records, Export and the like have routes of their own.
enum SettingsPage: Hashable {
    case you, units, numbers, coach, coachAccess, notifications, appearance, garmin, myNetDiary

    var title: String {
        switch self {
        case .you: "You"
        case .units: "Units"
        case .numbers: "Training numbers"
        case .coach: "Coach"
        case .coachAccess: CoachAccessText.title
        case .notifications: "Notifications"
        case .appearance: "Appearance"
        case .garmin: "Garmin"
        case .myNetDiary: IntegrationsText.myNetDiaryTitle
        }
    }

    /// What opening it counts as. The pages under Coach and Connections count with their parent.
    var feature: UsageFeature? {
        switch self {
        case .you: .settingsYou
        case .units: .settingsUnits
        case .numbers: .settingsNumbers
        case .coach: .settingsCoach
        case .notifications: .settingsNotifications
        case .appearance: .settingsAppearance
        case .coachAccess, .garmin, .myNetDiary: nil
        }
    }
}

struct SettingsPageView: View {
    let page: SettingsPage

    var body: some View {
        switch page {
        case .you: YouPage()
        case .units: UnitsPage()
        case .numbers: TrainingNumbersPage()
        case .coach: SettingsCoachPage()
        case .coachAccess: CoachAccessPage()
        case .notifications: NotificationsPage()
        case .appearance: AppearancePage()
        case .garmin: GarminPage()
        case .myNetDiary: MyNetDiaryPage()
        }
    }
}
