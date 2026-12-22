import AdaptivKit
import SwiftUI

/// The activity page's "Linked workout": the web app's `LinkSection`. It only shows what the activity as
/// read says, and hands every choice to its parent.
struct LinkedWorkoutSection: View {
    let state: ActivityLinkState
    let running: ActivityLinkAction?
    let message: String?
    let perform: (ActivityLinkAction) -> Void

    // Not private, or the memberwise initializer would be.
    @Environment(AppNavigator.self) var navigator
    @State var picked: ActivityLinkTarget?

    private var isBusy: Bool { running != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "Linked workout") { EmptyView() }
            if let message {
                NoticeView(tone: .error, text: message)
                    .accessibilityIdentifier(AccessibilityID.linkError)
            }
            VStack(alignment: .leading, spacing: 8) {
                if let linked = state.linked {
                    linkedRows(linked)
                } else {
                    unlinkedRows
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        // A choice that is no longer offered after a reload is forgotten.
        .onChange(of: state.options) {
            if !state.options.contains(where: { $0.target == picked }) { picked = nil }
        }
    }

    // MARK: - Linked

    @ViewBuilder private func linkedRows(_ linked: ActivityLinkState.Linked) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chips(linked) }
            VStack(alignment: .leading, spacing: 4) { chips(linked) }
        }
        workout(linked)
        if linked.isLinkedAutomatically {
            note("Linked automatically")
        }
        switch linked.status {
        case .suggested:
            suggestionButtons
            changeAndUnlink(linked)
            reviewRows
        case .confirmed:
            changeAndUnlink(linked)
        case .unknown:
            note(ActivityLinkState.unknownStatusExplanation)
        }
    }

    @ViewBuilder private func chips(_ linked: ActivityLinkState.Linked) -> some View {
        ChipView(linked.chip, color: Theme.structureText)
        if let score = linked.score {
            note(score)
        }
    }

    @ViewBuilder private func workout(_ linked: ActivityLinkState.Linked) -> some View {
        if let title = linked.title, let destination = linked.destination {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    switch destination {
                    case .session(let id): navigator.open(.session(id))
                    case .plan(let id): navigator.open(.workout(id))
                    }
                } label: {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.structureText)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the workout")
                .accessibilityIdentifier(AccessibilityID.linkWorkout)
                if let date = linked.date {
                    note(date)
                }
            }
        }
    }

    private var suggestionButtons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { confirmAndReject }
            VStack(alignment: .leading, spacing: 8) { confirmAndReject }
        }
    }

    @ViewBuilder private var confirmAndReject: some View {
        Button(running == .confirm ? "Confirming…" : "Confirm") { perform(.confirm) }
            .buttonStyle(AccentButtonStyle())
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.linkConfirm)
        Button(running == .reject ? "Rejecting…" : "Reject") { perform(.reject) }
            .buttonStyle(QuietButtonStyle())
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.linkReject)
    }

    @ViewBuilder private func changeAndUnlink(_ linked: ActivityLinkState.Linked) -> some View {
        LinkDisclosure(title: "Change", identifier: AccessibilityID.linkChange) {
            picker
        }
        LinkDisclosure(title: "Unlink", identifier: AccessibilityID.linkUnlink) {
            explained(
                linked.unlinkExplanation, action: .unlink, label: "Yes, unlink", pendingLabel: "Unlinking…",
                identifier: AccessibilityID.linkUnlinkConfirm)
        }
    }

    // MARK: - Not linked

    @ViewBuilder private var unlinkedRows: some View {
        Text(state.notLinkedTitle)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.foreground)
        picker
        reviewRows
        if state.showsUndoDismiss {
            LinkDisclosure(title: "Undo “not a workout”", identifier: AccessibilityID.linkUndo) {
                explained(
                    ActivityLinkState.undoExplanation, action: .undoDismiss, label: "Undo",
                    pendingLabel: "Undoing…", identifier: AccessibilityID.linkUndoConfirm)
            }
        }
        if state.showsRemoveRejection {
            LinkDisclosure(title: "Remove rejection", identifier: AccessibilityID.linkRemoveRejection) {
                explained(
                    ActivityLinkState.removeRejectionExplanation, action: .removeRejection,
                    label: "Remove rejection", pendingLabel: "Removing…",
                    identifier: AccessibilityID.linkRemoveRejectionConfirm)
            }
        }
    }

    // MARK: - Parts

    @ViewBuilder private var picker: some View {
        if state.options.isEmpty {
            note("No workouts on this day.")
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text("Workouts on this day")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                ForEach(state.options) { option in
                    optionRow(option)
                }
                Button(isLinking ? "Linking…" : "Link selected workout") {
                    if let picked { perform(.link(picked)) }
                }
                .buttonStyle(AccentButtonStyle())
                .disabled(isBusy || picked == nil)
                .accessibilityIdentifier(AccessibilityID.linkSubmit)
            }
        }
    }

    private var isLinking: Bool {
        if case .link? = running { true } else { false }
    }

    private func optionRow(_ option: ActivityLinkState.Option) -> some View {
        let isChosen = picked == option.target
        return Button {
            picked = option.target
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                Text(option.label)
                    .fontWeight(isChosen ? .heavy : .regular)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.subheadline)
            .multilineTextAlignment(.leading)
            .foregroundStyle(isChosen ? Theme.accentText : Theme.foreground)
            .padding(.vertical, 4)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.linkOption(optionId(option.target)))
    }

    private func optionId(_ target: ActivityLinkTarget) -> String {
        switch target {
        case .session(let id), .plan(let id): id.uuidString.lowercased()
        }
    }

    @ViewBuilder private var reviewRows: some View {
        if state.showsReviewActions {
            VStack(alignment: .leading, spacing: 0) {
                ReviewActionRows(
                    sport: state.sport, completeOptions: [], replaceOptions: state.replaceOptions,
                    showsDismiss: state.showsDismiss, running: runningChoice, isBusy: isBusy, failure: nil,
                    choose: choose)
            }
        }
    }

    private var runningChoice: ReviewChoice? {
        switch running {
        case .add?: .add
        case .replace(let planId)?: .replace(planId: planId)
        case .dismiss?: .dismiss
        default: nil
        }
    }

    private func choose(_ choice: ReviewChoice) {
        switch choice {
        case .add: perform(.add)
        case .replace(let planId): perform(.replace(planId: planId))
        case .dismiss: perform(.dismiss)
        // Completing a plan is offered only in the review sheet: there are no such rows here.
        case .complete: break
        }
    }

    private func explained(
        _ explanation: String, action: ActivityLinkAction, label: String, pendingLabel: String, identifier: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            note(explanation)
            Button(running == action ? pendingLabel : label) { perform(action) }
                .buttonStyle(QuietButtonStyle())
                .disabled(isBusy)
                .accessibilityIdentifier(identifier)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A line that shows more when tapped, as the web app's `details`.
private struct LinkDisclosure<Content: View>: View {
    let title: String
    let identifier: String
    @ViewBuilder let content: () -> Content

    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                isOpen.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.bold))
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(identifier)
            if isOpen {
                content()
            }
        }
    }
}

/// The web app's `secondaryButton`.
private struct QuietButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.foreground)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Theme.cell, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
    }
}
