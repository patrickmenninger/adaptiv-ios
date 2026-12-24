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
            SectionTitle(title: "Linked workout")
            if let message {
                NoticeView(tone: .error, text: message)
                    .accessibilityIdentifier(AccessibilityID.linkError)
            }
            if let linked = state.linked {
                linkedRows(linked)
            } else {
                unlinkedRows
            }
        }
        // A choice that is no longer offered after a reload is forgotten.
        .onChange(of: state.options) {
            if !state.options.contains(where: { $0.target == picked }) { picked = nil }
        }
    }

    // MARK: - Linked

    @ViewBuilder private func linkedRows(_ linked: ActivityLinkState.Linked) -> some View {
        status(linked)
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

    private func status(_ linked: ActivityLinkState.Linked) -> some View {
        Text([linked.chip, linked.score].compactMap { $0 }.joined(separator: ", "))
            .font(.dm(15, .semibold))
            .foregroundStyle(Theme.structureText)
    }

    @ViewBuilder private func workout(_ linked: ActivityLinkState.Linked) -> some View {
        if let title = linked.title, let destination = linked.destination {
            Button {
                switch destination {
                case .session(let id): navigator.open(.session(id))
                case .plan(let id): navigator.open(.workout(id))
                }
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.dm(17, .semibold)).foregroundStyle(Theme.foreground)
                        if let date = linked.date {
                            Text(date).font(.dm(14)).foregroundStyle(Theme.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Icon.chevronRight.view(16).foregroundStyle(Theme.structureText)
                }
                .frame(minHeight: 56)
                .overlay(alignment: .bottom) { Hairline() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the workout")
            .accessibilityIdentifier(AccessibilityID.linkWorkout)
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
            .buttonStyle(.pill())
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.linkConfirm)
        Button(running == .reject ? "Rejecting…" : "Reject") { perform(.reject) }
            .buttonStyle(.pill(.quiet))
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.linkReject)
    }

    @ViewBuilder private func changeAndUnlink(_ linked: ActivityLinkState.Linked) -> some View {
        DisclosureLine(title: "Change", identifier: AccessibilityID.linkChange) {
            picker
        }
        DisclosureLine(title: "Unlink", identifier: AccessibilityID.linkUnlink) {
            explained(
                linked.unlinkExplanation, action: .unlink, label: "Yes, unlink", pendingLabel: "Unlinking…",
                identifier: AccessibilityID.linkUnlinkConfirm)
        }
    }

    // MARK: - Not linked

    @ViewBuilder private var unlinkedRows: some View {
        Text(state.notLinkedTitle)
            .font(.dm(16, .medium))
            .foregroundStyle(Theme.foreground)
        picker
        reviewRows
        if state.showsUndoDismiss {
            DisclosureLine(title: "Undo “not a workout”", identifier: AccessibilityID.linkUndo) {
                explained(
                    ActivityLinkState.undoExplanation, action: .undoDismiss, label: "Undo",
                    pendingLabel: "Undoing…", identifier: AccessibilityID.linkUndoConfirm)
            }
        }
        if state.showsRemoveRejection {
            DisclosureLine(title: "Remove rejection", identifier: AccessibilityID.linkRemoveRejection) {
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
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
                    .accessibilityAddTraits(.isHeader)
                ForEach(state.options) { option in
                    PickRow(
                        title: option.label, isOn: picked == option.target,
                        identifier: AccessibilityID.linkOption(optionId(option.target))
                    ) {
                        picked = option.target
                    }
                    .disabled(isBusy)
                }
                Button(isLinking ? "Linking…" : "Link selected workout") {
                    if let picked { perform(.link(picked)) }
                }
                .buttonStyle(.pill())
                .disabled(isBusy || picked == nil)
                .padding(.top, 8)
                .accessibilityIdentifier(AccessibilityID.linkSubmit)
            }
        }
    }

    private var isLinking: Bool {
        if case .link? = running { true } else { false }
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
                .buttonStyle(.pill(.quiet))
                .disabled(isBusy)
                .accessibilityIdentifier(identifier)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.dm(15))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}
