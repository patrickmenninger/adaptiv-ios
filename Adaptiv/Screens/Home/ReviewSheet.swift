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
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.muted)
            if let item {
                if items.count > 1 {
                    Button("‹ All activities") { pickedId = nil }
                        .font(.footnote.weight(.bold))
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

    @State private var isReplacing = false
    @State private var chosenId: UUID?

    private var isBusy: Bool { running != nil }
    private var added: String { ActivityText.addedWorkoutTitle(item.sport) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            facts
            VStack(alignment: .leading, spacing: 0) {
                completeRows
                addRow
                if !item.replaceOptions.isEmpty {
                    replaceRows
                }
                dismissRow
                SheetRow(title: Text("Open activity"), hint: "›", action: open)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.reviewOpen)
            }
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(when)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.muted)
            Text(summary.line.isEmpty ? "No distance or time reported" : summary.line)
                .font(.headline.weight(.heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            if let suggestion = item.suggestion {
                Text("Garmin suggested \(suggestion.title), but it has not been confirmed.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            Text("No workout is linked to this activity yet.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }

    private var when: String {
        let day = DateText.formatCalendarDate(item.localDate.description, style: .weekday)
        guard let time = TimeFormat.formatInstantTime12(item.startTime.date, timeZone: timeZone) else { return day }
        return "\(day) · \(time)"
    }

    private var completeRows: some View {
        ForEach(item.completeOptions) { option in
            SheetRow(
                title: running == .complete(planId: option.id)
                    ? Text("Completing…") : Text("Complete \(Text(option.title).bold())"),
                hint: TimeFormat.formatTime12(option.time)
            ) {
                choose(.complete(planId: option.id))
            }
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.reviewComplete(option.id.uuidString.lowercased()))
            error(for: .complete(planId: option.id))
        }
    }

    @ViewBuilder private var addRow: some View {
        SheetRow(title: Text(running == .add ? "Adding…" : "Add as a workout"), hint: "as \(added)") {
            choose(.add)
        }
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.reviewAdd)
        error(for: .add)
    }

    @ViewBuilder private var replaceRows: some View {
        SheetRow(title: Text("Replace…"), hint: isReplacing ? "Cancel" : "a planned workout") {
            isReplacing.toggle()
            chosenId = nil
        }
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.reviewReplace)
        if isReplacing {
            ForEach(item.replaceOptions) { option in
                replaceOption(option)
            }
            if let picked = item.replaceOptions.first(where: { $0.id == chosenId }) {
                confirm(picked)
            }
        }
    }

    private func replaceOption(_ option: ReviewOption) -> some View {
        let isChosen = chosenId == option.id
        return Button {
            chosenId = option.id
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                Text(option.title)
                    .fontWeight(isChosen ? .heavy : .semibold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let time = TimeFormat.formatTime12(option.time) {
                    Text(time)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.muted2)
                }
            }
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            .foregroundStyle(isChosen ? Theme.accentText : Theme.foreground)
            .padding(.leading, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.reviewOption(option.id.uuidString.lowercased()))
    }

    private func confirm(_ picked: ReviewOption) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(
                "\(picked.title) will be marked skipped, replaced by \(added). Unlinking the \(added) workout brings it back."
            )
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            Button {
                choose(.replace(planId: picked.id))
            } label: {
                Text(running == .replace(planId: picked.id) ? "Replacing…" : "Replace \(picked.title)")
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Theme.accentText)
            .frame(minHeight: 44)
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.reviewConfirmReplace)
            error(for: .replace(planId: picked.id))
        }
        .padding(.leading, 12)
    }

    @ViewBuilder private var dismissRow: some View {
        SheetRow(title: Text(running == .dismiss ? "Dismissing…" : "Not a workout"), hint: "hide from review") {
            choose(.dismiss)
        }
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.reviewDismiss)
        error(for: .dismiss)
    }

    @ViewBuilder private func error(for choice: ReviewChoice) -> some View {
        if let failure, failure.choice == choice {
            Text(failure.message)
                .font(.footnote)
                .foregroundStyle(Theme.danger)
                .padding(.bottom, 8)
                .accessibilityIdentifier(AccessibilityID.reviewError)
        }
    }
}

/// A line of the sheet: what it does on the left, a quiet hint on the right.
private struct SheetRow: View {
    let title: Text
    let hint: String?
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: Text, hint: String?, action: @escaping () -> Void) {
        self.title = title
        self.hint = hint
        self.action = action
    }

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 12))
        Button(action: action) {
            layout {
                title
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let hint {
                    Text(hint)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.muted2)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
            }
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
    }
}
