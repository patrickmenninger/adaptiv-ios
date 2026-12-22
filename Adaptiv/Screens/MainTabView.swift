import SwiftUI

/// The web app's tab bar: Home, Calendar, Goals, More.
struct MainTabView: View {
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                stack {
                    PlaceholderView(title: "Home", message: "Home comes in a later update.")
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabHome)

            Tab("Calendar", systemImage: "calendar") {
                stack {
                    PlaceholderView(title: "Calendar", message: "Calendar comes in a later update.")
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabCalendar)

            Tab("Goals", systemImage: "target") {
                stack {
                    PlaceholderView(title: "Goals", message: "Goals come in a later update.")
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabGoals)

            Tab("More", systemImage: "ellipsis") {
                stack {
                    MoreView()
                }
            }
            .accessibilityIdentifier(AccessibilityID.tabMore)
        }
        // The active tab uses the text colour; tappable text inside each tab uses `structure-text`.
        .tint(Theme.foreground)
    }

    private func stack<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
        }
        .tint(Theme.structureText)
    }
}
