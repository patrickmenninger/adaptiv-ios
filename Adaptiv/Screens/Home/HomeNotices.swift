import AdaptivKit
import SwiftUI

/// Behind the bell: what waits for the user. Each line leads to where it is settled.
struct HomeNotices: View {
    let notice: KeyNotice?
    let reviewItems: [GarminReviewViewData.Item]
    let unit: DistanceUnit
    let generalNote: TodaySummary.GeneralNote?
    let openReview: () -> Void
    @Environment(AppNavigator.self) private var navigator
    @Environment(CoachModel.self) private var coach
    @Environment(\.closePopup) private var close

    var body: some View {
        VStack(spacing: 0) {
            if let notice {
                line(.setConnections, "Garmin", notice.message) { navigator.open(.integrations) }
            }
            if !reviewItems.isEmpty {
                line(.history, reviewTitle, reviewDetail) { openReview() }
                    .accessibilityIdentifier(AccessibilityID.reviewRow)
            }
            if coach.pendingCount > 0 {
                line(.setCoach, "Coach", CoachPending.text(coach.pendingCount)) { navigator.open(.coach) }
                    .accessibilityIdentifier(AccessibilityID.homeCoachPending)
            }
            if generalNote != nil {
                line(.setCoach, "Coach", "A note about your week") { navigator.open(.coach) }
            }
            if notice == nil, reviewItems.isEmpty, coach.pendingCount == 0, generalNote == nil {
                Text("Nothing needs you right now.")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            }
        }
    }

    private var reviewTitle: String {
        reviewItems.count == 1 ? "Garmin activity to review" : "\(reviewItems.count) Garmin activities to review"
    }

    private var reviewDetail: String {
        reviewItems.count == 1 ? reviewItems.first.map { ActivityText.reviewSummary($0, unit: unit).short } ?? "" : "Link them to your workouts"
    }

    private func line(_ icon: Icon, _ title: String, _ detail: String, open: @escaping () -> Void) -> some View {
        Button {
            close()
            // Once the popup is gone: a sheet or a page cannot open over it.
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                open()
            }
        } label: {
            HStack(spacing: 14) {
                icon.view(24).foregroundStyle(Theme.structureText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.dm(16, .bold)).foregroundStyle(Theme.foreground)
                    Text(detail).font(.dm(14)).foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon.chevronRight.view(18).foregroundStyle(Theme.muted)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
