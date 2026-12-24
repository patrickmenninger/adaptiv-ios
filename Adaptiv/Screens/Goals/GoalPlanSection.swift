import AdaptivKit
import SwiftUI

/// The plan card and the plan request of the goal page, below the goal's actions.
struct GoalPlanSection: View {
    private struct Cancelling: Identifiable {
        /// The plan's.
        let id: UUID
        let warning: String
    }

    let view: GoalViewData

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var writer = PlanWriteModel()
    @State private var cancelling: Cancelling?
    @State private var showsOverview = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let plan = view.plan {
                planCard(PlanCardPage(plan, today: view.today, timezone: view.timezone))
            }
            if let card = PlanRequestCard(view) {
                requestCard(card)
            }
        }
        .sheet(item: $cancelling) { plan in
            PlanCancelSheet(warning: plan.warning) { reason in
                await cancel(plan.id, reason: reason)
            }
        }
    }

    // MARK: - The plan

    private func planCard(_ plan: PlanCardPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(PlanCardPage.title)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                Text(plan.summary)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
                Text(plan.meta)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
                if let overview = plan.overview {
                    overviewToggle
                    if showsOverview {
                        PlanOverviewView(overview: overview)
                    }
                }
                Button {
                    cancelling = Cancelling(
                        id: plan.id, warning: PlanText.cancelWarning(upcoming: plan.upcomingCoachWorkouts))
                } label: {
                    Text("Cancel plan").foregroundStyle(Theme.danger)
                }
                .buttonStyle(QuietButtonStyle())
                .disabled(writer.running != nil)
                .accessibilityIdentifier(AccessibilityID.planCancel)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private var overviewToggle: some View {
        Button {
            showsOverview.toggle()
        } label: {
            HStack {
                Text(PlanCardPage.overviewLabel)
                    .font(.app(.subheadline, .medium))
                Spacer()
                Image(systemName: showsOverview ? "chevron.down" : "chevron.forward")
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsOverview ? "Expanded" : "Collapsed")
        .accessibilityIdentifier(AccessibilityID.planOverview)
    }

    // MARK: - The request

    private func requestCard(_ card: PlanRequestCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(PlanRequestCard.title)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(card.lines.enumerated()), id: \.offset) { line in
                Text(line.element.text)
                    .font(.app(.subheadline))
                    .foregroundStyle(color(line.element.tone))
            }
            requestButtons(card)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder private func requestButtons(_ card: PlanRequestCard) -> some View {
        if let proposal = card.reviewProposalID {
            Button(PlanRequestCard.reviewLabel) {
                navigator.open(.planReview(goalID: view.goal.id, proposalID: proposal))
            }
            .buttonStyle(AccentButtonStyle())
            .accessibilityIdentifier(AccessibilityID.planReview)
        }
        if let label = card.startLabel {
            Button(label) { navigator.open(.planRequest(view.goal.id)) }
                .buttonStyle(AccentButtonStyle())
                .accessibilityIdentifier(AccessibilityID.planStart)
        }
        if card.offersRetry, let id = card.requestID {
            Button(isRetrying ? "Retrying…" : PlanRequestCard.retryLabel) { perform(.retry(id)) }
                .buttonStyle(QuietButtonStyle())
                .disabled(writer.running != nil)
                .accessibilityIdentifier(AccessibilityID.planRetry)
        }
        if card.offersCancel, let id = card.requestID {
            Button(PlanRequestCard.cancelLabel) { perform(.cancelRequest(id)) }
                .buttonStyle(QuietButtonStyle())
                .disabled(writer.running != nil)
                .accessibilityIdentifier(AccessibilityID.planCancelRequest)
        }
    }

    private var isRetrying: Bool {
        if case .retry? = writer.running { true } else { false }
    }

    private func color(_ tone: PlanRequestCard.Tone) -> Color {
        switch tone {
        case .normal: Theme.foreground
        case .muted: Theme.muted
        case .error: Theme.danger
        }
    }

    // MARK: - Writing

    private func write(_ command: PlanCommand) async -> PlanWriteModel.Outcome {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
            return .ignored
        }
        return await writer.perform(
            command, goalID: view.goal.id, userId: userId, dependencies: dependencies, changes: changes)
    }

    private func perform(_ command: PlanCommand) {
        Task {
            switch await write(command) {
            case .done(let notice):
                navigator.goalNotice = notice
            case .failed(let failure):
                navigator.goalNotice = GoalPageNotice(goalID: view.goal.id, isError: true, text: failure.message)
            case .ignored:
                break
            }
        }
    }

    /// - Returns: what to show in the sheet, or nil when it may close.
    private func cancel(_ planID: UUID, reason: String) async -> String? {
        switch await write(.cancelPlan(planID, PlanCancelReason.body(reason))) {
        case .done(let notice):
            navigator.goalNotice = notice
            return nil
        case .failed(let failure):
            return ([failure.message] + failure.details).joined(separator: "\n")
        case .ignored:
            return PlanWrite.cancelPlan(planID).unsure
        }
    }
}
