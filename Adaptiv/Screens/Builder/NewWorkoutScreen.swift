import AdaptivKit
import SwiftUI

/// Which type of workout to plan on a day.
struct NewWorkoutScreen: View {
    /// The day it is meant for; nil is today.
    let date: CalendarDate?

    @Environment(AppNavigator.self) private var navigator

    init(date: CalendarDate?) {
        self.date = date
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageTop()
                VStack(alignment: .leading, spacing: 2) {
                    Text("New workout").font(.dm(28, .bold)).foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Text("Choose a type to plan on your calendar").font(.dm(14)).foregroundStyle(Theme.muted)
                }
                TypeChoice { navigator.open(.newWorkoutType($0, date)) }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 8)
        }
        .screenBackground()
        .ownTop()
    }
}
