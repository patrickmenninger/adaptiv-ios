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
        VStack(alignment: .leading, spacing: 24) {
            if let plan = view.plan {
                planCard(PlanCardPage(plan, today: view.today, timezone: view.timezone))
            }
            if let card = PlanRequestCard(view) {
                requestCard(card)
            }
        }
        .padding(.top, view.plan == nil && PlanRequestCard(view) == nil ? 0 : 24)
        .popup(
            isPresented: Binding(get: { cancelling != nil }, set: { if !$0 { cancelling = nil } }),
            title: "Cancel this plan?"
        ) {
            if let plan = cancelling {
                PlanCancelCard(warning: plan.warning) { reason in
                    await cancel(plan.id, reason: reason)
                }
            }
        }
    }

    // MARK: - The plan

    private func planCard(_ plan: PlanCardPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: PlanCardPage.title)
            Text(plan.summary)
                .font(.dm(16))
                .foregroundStyle(Theme.foreground)
            Text(plan.meta)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            if let overview = plan.overview {
                overviewToggle
                if showsOverview {
                    PlanOverviewView(overview: overview)
                }
            }
            SettingsLink(title: "Cancel plan", color: Theme.danger) {
                cancelling = Cancelling(
                    id: plan.id, warning: PlanText.cancelWarning(upcoming: plan.upcomingCoachWorkouts))
            }
            .disabled(writer.running != nil)
            .accessibilityIdentifier(AccessibilityID.planCancel)
        }
    }

    private var overviewToggle: some View {
        Button {
            showsOverview.toggle()
        } label: {
            HStack {
                Text(PlanCardPage.overviewLabel)
                    .font(.dm(16, .medium))
                    .foregroundStyle(Theme.foreground)
                Spacer()
                (showsOverview ? Icon.chevronUp : Icon.chevronDown).view(16)
                    .foregroundStyle(Theme.structureText)
            }
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsOverview ? "Expanded" : "Collapsed")
        .accessibilityIdentifier(AccessibilityID.planOverview)
    }

    // MARK: - The request

    private func requestCard(_ card: PlanRequestCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: PlanRequestCard.title)
            ForEach(Array(card.lines.enumerated()), id: \.offset) { line in
                Text(line.element.text)
                    .font(.dm(15))
                    .foregroundStyle(color(line.element.tone))
            }
            requestButtons(card)
        }
    }

    @ViewBuilder private func requestButtons(_ card: PlanRequestCard) -> some View {
        if let proposal = card.reviewProposalID {
            Button(PlanRequestCard.reviewLabel) {
                navigator.open(.planReview(goalID: view.goal.id, proposalID: proposal))
            }
            .buttonStyle(.pill(.large))
            .accessibilityIdentifier(AccessibilityID.planReview)
        }
        if let label = card.startLabel {
            Button(label) { navigator.open(.planRequest(view.goal.id)) }
                .buttonStyle(.pill(.large))
                .accessibilityIdentifier(AccessibilityID.planStart)
        }
        if card.offersRetry, let id = card.requestID {
            SettingsLink(title: isRetrying ? "Retrying…" : PlanRequestCard.retryLabel) { perform(.retry(id)) }
                .disabled(writer.running != nil)
                .accessibilityIdentifier(AccessibilityID.planRetry)
        }
        if card.offersCancel, let id = card.requestID {
            SettingsLink(title: PlanRequestCard.cancelLabel, color: Theme.danger) { perform(.cancelRequest(id)) }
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

    /// - Returns: what to show in the popup, or nil when it may close.
    private func cancel(_ planID: UUID, reason: String) async -> String? {
        switch await write(.cancelPlan(planID, PlanCancelReason.body(reason))) {
        case .done(let notice):
            navigator.goalNotice = notice
            return nil
        case .failed(let failure):
            let text = ([failure.message] + failure.details).joined(separator: "\n")
            // A popup closed while this ran cannot say it, so the page does.
            if cancelling == nil {
                navigator.goalNotice = GoalPageNotice(goalID: view.goal.id, isError: true, text: text)
            }
            return text
        case .ignored:
            return PlanWrite.cancelPlan(planID).unsure
        }
    }
}
