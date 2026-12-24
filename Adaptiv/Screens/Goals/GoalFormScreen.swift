import AdaptivKit
import SwiftUI

/// The web app's goal form as a screen of its own, for a new goal and for editing one (A5-3).
struct GoalFormScreen: View {
    /// What the form was opened with.
    private struct Loaded {
        let context: GoalFormContext
        /// `updatedAt` of the edited goal, as received.
        let updatedAt: String?
        /// The goals there were before a new one.
        let existing: Set<UUID>
        let initial: GoalForm
    }

    private enum Phase {
        case loading
        case failed(UserFacingError)
        case unsupported
        case ready(Loaded)
    }

    /// Nil for a new goal.
    let goalID: UUID?

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(\.dismiss) private var dismiss
    @State private var phase = Phase.loading
    @State private var form = GoalForm()
    @State private var problems = GoalFormProblems()
    @State private var saver = GoalSaveModel()
    /// Saved and on its way out: nothing is left to ask about.
    @State private var isSaved = false
    @State private var isAskingToReload = false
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
        .navigationTitle(goalID == nil ? "New goal" : "Edit goal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .leaveGuard(isDirty: isDirty, isBusy: saver.isSaving, title: "Discard your changes to this goal?")
        .onChange(of: form) { old, new in problems.clear(from: old, to: new) }
        .task(id: attempt) { await load() }
        .alert("Discard your changes to this goal?", isPresented: $isAskingToReload) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard", role: .destructive) { reload() }
        } message: {
            Text("The latest version replaces what you changed here.")
        }
    }

    private var isDirty: Bool {
        if case .ready(let loaded) = phase { form != loaded.initial && !isSaved } else { false }
    }

    @ViewBuilder private var page: some View {
        switch phase {
        case .loading:
            LoadingCards(count: 4)
        case .failed(let error):
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { reload() } : nil)
        case .unsupported:
            EmptyCard(title: "This goal cannot be edited here.")
        case .ready(let loaded):
            GoalFormFields(form: $form, context: loaded.context, problems: problems)
                .disabled(saver.isSaving)
            if let failure = saver.failure {
                failureCard(failure)
            }
            saveButton(loaded)
        }
    }

    private func failureCard(_ failure: GoalSaveModel.Failure) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(
                tone: .error, text: ([failure.message] + failure.details.map { "• \($0)" }).joined(separator: "\n")
            )
            .accessibilityIdentifier(AccessibilityID.goalFormError)
            if failure.canReload {
                Button("Reload the latest version") { isAskingToReload = true }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.goalFormReload)
            }
        }
    }

    private func saveButton(_ loaded: Loaded) -> some View {
        let isOff = saver.isSaving || isSaved
        return Button {
            save(loaded)
        } label: {
            Text(saver.isSaving ? "Saving…" : goalID == nil ? "Create goal" : "Save changes")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
        .accessibilityIdentifier(AccessibilityID.goalFormSave)
    }

    // MARK: - Loading and saving

    private func reload() {
        saver.failure = nil
        problems = GoalFormProblems()
        phase = .loading
        attempt += 1
    }

    private func load() async {
        // Coming back to the screen must not replace what was typed.
        if case .ready = phase { return }
        guard let dependencies = session.dependencies else { return }
        phase = .loading
        do {
            if let goalID {
                let view = try await dependencies.api.read(ViewRequest<GoalViewData>.goal(goalID))
                let goal = view.goal
                guard GoalPage(view).canEdit,
                    let initial = GoalForm(goal, weightUnit: view.units.weight, distanceUnit: view.units.distance)
                else {
                    phase = .unsupported
                    return
                }
                form = initial
                phase = .ready(
                    Loaded(context: GoalFormContext(view), updatedAt: goal.updatedAt, existing: [], initial: initial))
            } else {
                let goals = try await dependencies.api.fetch(GoalsViewData.self).value
                let profile = try await dependencies.api.settings().profile
                let context = GoalFormContext(
                    goals: goals, weightUnit: profile.weightUnit, distanceUnit: profile.distanceUnit)
                let initial = GoalForm()
                form = initial
                phase = .ready(
                    Loaded(context: context, updatedAt: nil, existing: Set(goals.goals.map(\.id)), initial: initial))
            }
        } catch {
            // A cancelled load leaves the placeholder; the next one starts over.
            if let failure = UserFacingError(error) { phase = .failed(failure) }
        }
    }

    private func save(_ loaded: Loaded) {
        guard !saver.isSaving, case .signedIn(let userId, _) = session.state,
            let dependencies = session.dependencies
        else { return }
        Keyboard.hide()
        problems = form.problems(loaded.context)
        guard let body = form.body(loaded.context) else {
            saver.failure = GoalSaveModel.Failure(message: GoalForm.fixFields)
            AccessibilityNotification.Announcement(GoalForm.fixFields).post()
            return
        }
        Task {
            if let goalID, let updatedAt = loaded.updatedAt {
                if await saver.update(
                    goalID, body, loadedAt: updatedAt, userId: userId, dependencies: dependencies, changes: changes)
                {
                    isSaved = true
                    dismiss()
                }
            } else if let id = await saver.create(
                body, existing: loaded.existing, userId: userId, dependencies: dependencies, changes: changes)
            {
                isSaved = true
                navigator.close(.newGoal)
                navigator.open(.goal(id))
            }
            if let failure = saver.failure {
                AccessibilityNotification.Announcement(failure.message).post()
            }
        }
    }
}
