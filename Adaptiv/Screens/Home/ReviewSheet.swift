import AdaptivKit
import SwiftUI

/// The Garmin review sheet: one activity shows its actions at once, several are listed first.
struct ReviewSheet: View {
    let review: RemoteViewModel<GarminReviewViewData>
    let distanceUnit: DistanceUnit
    let timeZone: String
    /// Only this activity, when the sheet was opened from its own line.
    let onlyId: UUID?
    /// Opens the activity's screen, for a presenter that has to close itself first.
    let openActivity: ((UUID) -> Void)?

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(\.dismiss) private var dismiss
    @State private var writer = ReviewWriteModel()
    @State private var pickedId: UUID?

    init(
        review: RemoteViewModel<GarminReviewViewData>, distanceUnit: DistanceUnit, timeZone: String,
        onlyId: UUID? = nil, openActivity: ((UUID) -> Void)? = nil
    ) {
        self.review = review
        self.distanceUnit = distanceUnit
        self.timeZone = timeZone
        self.onlyId = onlyId
        self.openActivity = openActivity
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    content
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(writer.running != nil)
                        .accessibilityIdentifier(AccessibilityID.reviewClose)
                }
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(writer.running != nil)
    }

    private var items: [GarminReviewViewData.Item] {
        let all = review.value?.items ?? []
        guard let onlyId else { return all }
        return all.filter { $0.id == onlyId }
    }

    private var item: GarminReviewViewData.Item? {
        items.first { $0.id == pickedId } ?? (items.count == 1 ? items.first : nil)
    }

    private var title: String {
        item.map { ActivityText.reviewSummary($0, unit: distanceUnit).sport } ?? "Garmin activities"
    }

    @ViewBuilder private var content: some View {
        // A failure whose activity is no longer listed still has to be read.
        if let failure = writer.failure, !items.contains(where: { $0.id == failure.activityId }) {
            NoticeView(tone: .error, text: failure.message)
                .accessibilityIdentifier(AccessibilityID.reviewError)
        }
        if items.isEmpty {
            EmptyCard(title: "Nothing left to review")
        } else {
            Text(item == nil ? "To review" : "From Garmin · to review")
                .font(.app(.footnote, .semibold))
                .foregroundStyle(Theme.muted)
            if let item {
                if items.count > 1 {
                    Button("‹ All activities") { pickedId = nil }
                        .font(.app(.footnote, .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(minHeight: 44)
                        .disabled(writer.running != nil)
                        .accessibilityIdentifier(AccessibilityID.reviewBack)
                }
                detail(item)
                    .id(item.id)
            } else {
                list
            }
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                SheetRow(
                    title: Text(ActivityText.reviewSummary(item, unit: distanceUnit).short),
                    hint: DateText.formatCalendarDate(item.localDate.description, style: .weekday)
                ) {
                    writer.clearFailure()
                    pickedId = item.id
                }
                .accessibilityIdentifier(AccessibilityID.reviewItem(item.id.uuidString.lowercased()))
            }
        }
    }

    private func detail(_ item: GarminReviewViewData.Item) -> some View {
        ReviewDetail(
            item: item,
            summary: ActivityText.reviewSummary(item, unit: distanceUnit),
            timeZone: timeZone,
            running: writer.running,
            failure: writer.failure.flatMap { $0.activityId == item.id ? $0 : nil },
            choose: { choice in choose(choice, activityId: item.id) },
            open: {
                dismiss()
                if let openActivity {
                    openActivity(item.id)
                } else {
                    navigator.open(.activity(item.id))
                }
            })
    }

    private func choose(_ choice: ReviewChoice, activityId: UUID) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            let isDone = await writer.perform(
                choice, activityId: activityId, userId: userId, api: dependencies.api, review: review,
                changes: changes)
            if isDone {
                dismiss()
            } else if let failure = writer.failure {
                AccessibilityNotification.Announcement(failure.message).post()
            }
        }
    }
}

/// One activity: its summary, the suggestion it came with, and what can be done with it.
private struct ReviewDetail: View {
    let item: GarminReviewViewData.Item
    let summary: ReviewSummary
    let timeZone: String
    let running: ReviewChoice?
    let failure: ReviewWriteModel.Failure?
    let choose: (ReviewChoice) -> Void
    let open: () -> Void

    private var isBusy: Bool { running != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            facts
            VStack(alignment: .leading, spacing: 0) {
                ReviewActionRows(
                    sport: item.sport, completeOptions: item.completeOptions, replaceOptions: item.replaceOptions,
                    showsDismiss: true, running: running, isBusy: isBusy, failure: failure, choose: choose)
                SheetRow(title: Text("Open activity"), hint: "›", action: open)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.reviewOpen)
            }
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(when)
                .font(.app(.footnote, .semibold).monospacedDigit())
                .foregroundStyle(Theme.muted)
            Text(summary.line.isEmpty ? "No distance or time reported" : summary.line)
                .font(.app(.headline, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            if let suggestion = item.suggestion {
                Text("Garmin suggested \(suggestion.title), but it has not been confirmed.")
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            Text("No workout is linked to this activity yet.")
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
    }

    private var when: String {
        let day = DateText.formatCalendarDate(item.localDate.description, style: .weekday)
        guard let time = TimeFormat.formatInstantTime12(item.startTime.date, timeZone: timeZone) else { return day }
        return "\(day) · \(time)"
    }
}
