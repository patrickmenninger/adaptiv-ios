import AdaptivKit
import SwiftUI

/// The web app's plan-request page: the coach's questions, step by step. Kept in memory only.
struct PlanRequestScreen: View {
    private enum Phase {
        case loading
        case failed(UserFacingError)
        /// No questions, and why. `proposalID`: a plan waits for review.
        case blocked(String, proposalID: UUID?)
        case ready
    }

    let goalID: UUID

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var phase = Phase.loading
    /// Set once the phase is `ready`.
    @State private var form: PlanRequestForm?
    @State private var step = 0
    @State private var problems: [String: String] = [:]
    @State private var failure: PlanWriteModel.Failure?
    @State private var writer = PlanWriteModel()
    /// Sent and on its way out: nothing is left to ask about.
    @State private var isSent = false
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                page
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle(PlanRequestForm.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .leaveGuard(isDirty: isDirty, isBusy: writer.running != nil, title: "Discard your answers?")
        .onChange(of: form?.values) { old, new in clearProblems(from: old, to: new) }
        .task(id: attempt) { await load() }
    }

    private var isDirty: Bool { (form?.hasChanges ?? false) && !isSent }

    @ViewBuilder private var page: some View {
        switch phase {
        case .loading:
            LoadingCards(count: 3)
        case .failed(let error):
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { reload() } : nil)
        case .blocked(let text, let proposalID):
            blocked(text, proposalID: proposalID)
        case .ready:
            if let form = Binding($form) {
                questions(form)
            }
        }
    }

    @ViewBuilder private func blocked(_ text: String, proposalID: UUID?) -> some View {
        NoticeView(tone: .info, text: text)
        if let proposalID {
            Button(PlanRequestCard.reviewLabel) {
                navigator.open(.planReview(goalID: goalID, proposalID: proposalID))
            }
            .buttonStyle(AccentButtonStyle())
            .accessibilityIdentifier(AccessibilityID.planReview)
        }
        Button("Back to the goal") { navigator.close(.planRequest(goalID)) }
            .buttonStyle(QuietButtonStyle())
    }

    // MARK: - The form

    @ViewBuilder private func questions(_ form: Binding<PlanRequestForm>) -> some View {
        let value = form.wrappedValue
        Text(PlanRequestForm.subtitle)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
        progress(value)
        VStack(alignment: .leading, spacing: 20) {
            Text(value.stepTitle(step))
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            ForEach(value.questions(step: step)) { question in
                field(question, form: form)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .disabled(writer.running != nil || isSent)
        if let failure {
            NoticeView(
                tone: .error, text: ([failure.message] + failure.details.map { "• \($0)" }).joined(separator: "\n")
            )
            .accessibilityIdentifier(AccessibilityID.planError)
        }
        buttons(value)
    }

    private func progress(_ form: PlanRequestForm) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Step \(step + 1) of \(form.stepCount)")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            HStack(spacing: 6) {
                ForEach(0..<form.stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Theme.structure : Theme.cell)
                        .frame(height: 4)
                }
            }
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder private func field(_ question: PlanQuestion, form: Binding<PlanRequestForm>) -> some View {
        PlanQuestionField(question: question, form: form, error: problems[question.id])
        if question.id == "event_date", let note = form.wrappedValue.eventDateNote {
            Text(note)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
    }

    private func buttons(_ form: PlanRequestForm) -> some View {
        let isBusy = writer.running != nil || isSent
        return HStack(spacing: 8) {
            if step > 0 {
                Button("Back") { step -= 1 }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.planBack)
            }
            if step < form.stepCount - 1 {
                primaryButton("Next", id: AccessibilityID.planNext, isOff: isBusy) { next() }
            } else {
                primaryButton(
                    writer.running != nil ? PlanRequestForm.sendingLabel : PlanRequestForm.sendLabel,
                    id: AccessibilityID.planSend, isOff: isBusy
                ) { send() }
            }
        }
    }

    private func primaryButton(_ label: String, id: String, isOff: Bool, act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(label)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
        .accessibilityIdentifier(id)
    }

    // MARK: - Loading and sending

    private func reload() {
        phase = .loading
        attempt += 1
    }

    private func load() async {
        // Coming back to the screen must not replace what was typed.
        if case .ready = phase { return }
        guard let dependencies = session.dependencies else { return }
        phase = .loading
        do {
            switch try await dependencies.api.read(ViewRequest<PlanRequestViewData>.planRequest(goalID: goalID)) {
            case .goalClosed:
                phase = .blocked(PlanRequestForm.closedText, proposalID: nil)
            case .requestOpen(_, let request):
                phase = .blocked(PlanRequestForm.openText, proposalID: request.proposalId)
            case .unknown:
                phase = .blocked(PlanRequestForm.unknownText, proposalID: nil)
            case .form(let view):
                if let loaded = PlanRequestForm(view) {
                    form = loaded
                    step = 0
                    phase = .ready
                } else {
                    phase = .blocked(PlanRequestForm.unsupportedText, proposalID: nil)
                }
            }
        } catch {
            // A cancelled load leaves the placeholder; the next one starts over.
            if let failure = UserFacingError(error) { phase = .failed(failure) }
        }
    }

    private func clearProblems(from old: [String: PlanRaw]?, to new: [String: PlanRaw]?) {
        guard let old, let new else { return }
        for id in problems.keys where old[id] != new[id] {
            problems[id] = nil
        }
    }

    private func next() {
        guard let form else { return }
        Keyboard.hide()
        problems = form.problems(step: step)
        if problems.isEmpty {
            step += 1
        } else {
            AccessibilityNotification.Announcement(GoalForm.fixFields).post()
        }
    }

    private func send() {
        guard writer.running == nil, !isSent, let form, case .signedIn(let userId, _) = session.state,
            let dependencies = session.dependencies
        else { return }
        Keyboard.hide()
        failure = nil
        problems = form.problems
        guard let body = form.body else {
            step = form.firstStep(with: problems.keys) ?? step
            failure = PlanWriteModel.Failure(message: GoalForm.fixFields)
            AccessibilityNotification.Announcement(GoalForm.fixFields).post()
            return
        }
        Task {
            switch await writer.perform(
                .request(body), goalID: goalID, userId: userId, dependencies: dependencies, changes: changes)
            {
            case .done(let notice):
                isSent = true
                navigator.goalNotice = notice
                navigator.close(.planRequest(goalID))
            case .failed(let problem):
                failure = problem
                step = form.firstStep(with: problem.questions) ?? step
                AccessibilityNotification.Announcement(problem.message).post()
            case .ignored:
                break
            }
        }
    }
}
