import AdaptivKit
import SwiftUI

/// Home's line about changes waiting for a decision; nothing when there are none.
struct CoachPendingRow: View {
    @Environment(CoachModel.self) private var coach
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        if coach.pendingCount > 0 {
            Button {
                navigator.open(.coach)
            } label: {
                ListRow(icon: .setCoach, color: Theme.structureText, title: CoachPending.text(coach.pendingCount)) {
                    Text("Coach")
                }
                .card()
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.homeCoachPending)
        }
    }
}
