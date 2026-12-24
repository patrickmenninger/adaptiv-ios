import AdaptivKit
import SwiftUI

/// What can be done with a Garmin activity that nothing has claimed: complete a planned workout, add it
/// as a workout, replace a planned one, or say it is not a workout. The web app's `ReviewActions`, shared
/// by the review sheet and the activity page. Its parent stacks the rows without spacing.
struct ReviewActionRows: View {
    let sport: String?
    let completeOptions: [ReviewOption]
    let replaceOptions: [ReviewOption]
    let showsDismiss: Bool
    /// The one of these that is being sent.
    let running: ReviewChoice?
    /// Whether any write is running.
    let isBusy: Bool
    let failure: ReviewWriteModel.Failure?
    let choose: (ReviewChoice) -> Void

    // Not private, or the memberwise initializer would be.
    @State var isReplacing = false
    @State var chosenId: UUID?

    private var added: String { ActivityText.addedWorkoutTitle(sport) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            completeRows
            addRow
            if !replaceOptions.isEmpty {
                replaceRows
            }
            if showsDismiss {
                dismissRow
            }
        }
        // A choice that is no longer offered after a reload is forgotten.
        .onChange(of: replaceOptions) {
            if !replaceOptions.contains(where: { $0.id == chosenId }) { chosenId = nil }
        }
    }

    private var completeRows: some View {
        ForEach(completeOptions) { option in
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
            ForEach(replaceOptions) { option in
                replaceOption(option)
            }
            if let picked = replaceOptions.first(where: { $0.id == chosenId }) {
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
                        .font(.app(.caption, .semibold).monospacedDigit())
                        .foregroundStyle(Theme.muted2)
                }
            }
            .font(.app(.subheadline))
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
            .font(.app(.footnote))
            .foregroundStyle(Theme.muted)
            Button {
                choose(.replace(planId: picked.id))
            } label: {
                Text(running == .replace(planId: picked.id) ? "Replacing…" : "Replace \(picked.title)")
            }
            .font(.app(.subheadline, .bold))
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
                .font(.app(.footnote))
                .foregroundStyle(Theme.danger)
                .padding(.bottom, 8)
                .accessibilityIdentifier(AccessibilityID.reviewError)
        }
    }
}

/// A line of the sheet: what it does on the left, a quiet hint on the right.
struct SheetRow: View {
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
                    .font(.app(.subheadline, .bold))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let hint {
                    Text(hint)
                        .font(.app(.caption, .semibold).monospacedDigit())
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
