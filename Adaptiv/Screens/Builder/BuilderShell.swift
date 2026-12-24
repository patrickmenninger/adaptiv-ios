import AdaptivKit
import SwiftUI
import UIKit

/// What every builder does around its content: loading, the fields around it, the question before
/// unsaved changes are lost, and saving: on one or several days, as an edit, as a general workout, or
/// by starting it.
struct BuilderShell<Draft: BuilderDraft, Content: View>: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    /// Only in the "Start workout" sheet.
    @Environment(StartFlow.self) private var startFlow: StartFlow?
    @Environment(\.dismiss) private var dismiss
    @Bindable private var model: BuilderModel<Draft>
    private let title: String
    private let sport: Binding<Sport>?
    private let blocked: () -> PlanSaveModel.Failure?
    private let refused: () -> Void
    private let content: Content

    @State private var saver = PlanSaveModel()
    /// Saved and on its way out: nothing is left to ask about.
    @State private var isSaved = false
    @State private var isAskingToReload = false

    /// - Parameters:
    ///   - sport: Only for cardio workouts.
    ///   - blocked: Why a save is not even tried, apart from the server's rules.
    ///   - refused: A save was refused, here or by the server.
    init(
        model: BuilderModel<Draft>, title: String, sport: Binding<Sport>? = nil,
        blocked: @escaping () -> PlanSaveModel.Failure? = { nil }, refused: @escaping () -> Void = {},
        @ViewBuilder content: () -> Content
    ) {
        self.model = model
        self.title = title
        self.sport = sport
        self.blocked = blocked
        self.refused = refused
        self.content = content()
    }

    var body: some View {
        ScrollView {
            // A plain stack, so that every part exists for VoiceOver.
            VStack(alignment: .leading, spacing: 16) {
                page
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .toolbar(hidesTabBar ? .hidden : .automatic, for: .tabBar)
        // As in the web app, the start sheet asks nothing before it is left.
        .leaveGuard(isDirty: model.isDirty && !isSaved && !model.target.isAdhoc, isBusy: saver.isSaving)
        .interactiveDismissDisabled(saver.isSaving)
        .task { await load() }
        .alert("Discard your changes to this workout?", isPresented: $isAskingToReload) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard", role: .destructive) { reload() }
        } message: {
            Text("The latest version replaces what you changed here.")
        }
    }

    private var hidesTabBar: Bool {
        if case .unsupported = model.phase { false } else { true }
    }

    @ViewBuilder private var page: some View {
        switch model.phase {
        case .loading:
            LoadingCards(count: 4)
        case .failed(let error):
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { reload() } : nil)
        case .unsupported(let message, let hint):
            EmptyCard(title: message, hint: hint)
        case .ready:
            form
        }
    }

    @ViewBuilder private var form: some View {
        if case .editTemplate = model.target {
            Text("Changes apply the next time you assign it. Days already planned keep their version.")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        }
        if let planning = model.planning {
            PlanDetailsFields(
                details: $model.draft.details, days: $model.days, dayError: $model.dayError,
                allowsSeveralDays: !model.isEditing, today: planning.today, weekStart: planning.weekStart,
                goals: model.goals, titleError: saver.failure == nil ? nil : model.problems.title,
                instructionsError: saver.failure == nil ? nil : model.problems.instructions, sport: sport,
                scope: scope)
        }
        content
        if model.isEditing {
            BuilderField(label: "Reason for change (your coach sees this)") {
                TextField("", text: $model.reason.limited(to: PlanDetails.reasonLimit))
                    .builderInput()
                    .accessibilityLabel("Reason for change")
                    .accessibilityIdentifier(AccessibilityID.builderReason)
            }
        }
        if case .adhoc(let replaceable) = model.target, !replaceable.isEmpty {
            todaysPlan(replaceable)
        }
        if let failure = saver.failure {
            failureCard(failure)
        }
        if let running = blockingSession {
            runningNotice(running)
        }
        saveButton
        if model.target.isAdhoc {
            emptyButton
        }
    }

    private var scope: PlanDetailsFields.Scope {
        if model.target.isAdhoc { return .titleOnly }
        return model.target.isTemplate ? .template : .dated
    }

    /// Nothing can be started while a workout is running.
    private var blockingSession: UUID? {
        model.target.isAdhoc && !isSaved ? activeSession.value?.session?.id : nil
    }

    private func todaysPlan(_ replaceable: [StartRules.Replaceable]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today's plan")
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            choice("Add as an extra workout", isOn: model.replaces == nil, id: AccessibilityID.startAsExtra) {
                model.replaces = nil
            }
            ForEach(replaceable) { workout in
                choice(
                    workout.label, isOn: model.replaces == workout.id,
                    id: AccessibilityID.startReplace(workout.id.uuidString.lowercased())
                ) {
                    model.replaces = workout.id
                }
            }
        }
    }

    private func choice(_ text: String, isOn: Bool, id: String, select: @escaping () -> Void) -> some View {
        Button(action: select) {
            HStack(spacing: 10) {
                Image(systemName: isOn ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isOn ? Theme.structureText : Theme.muted)
                    .accessibilityHidden(true)
                Text(text)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func runningNotice(_ id: UUID) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: StartRules.blockedMessage)
            runningLink(id)
        }
    }

    private func runningLink(_ id: UUID) -> some View {
        Button("Go to the running workout") { startFlow?.sessionId = id }
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .accessibilityIdentifier(AccessibilityID.startRunning)
    }

    private var emptyButton: some View {
        let isOff = saver.isSaving || isSaved || blockingSession != nil
        return Button {
            save(isEmpty: true)
        } label: {
            Text("Start with nothing")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
        .accessibilityIdentifier(AccessibilityID.startEmpty)
    }

    private func failureCard(_ failure: PlanSaveModel.Failure) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(
                tone: .error,
                text: ([failure.message] + failure.details.map { "• \($0)" }).joined(separator: "\n")
            )
            .accessibilityIdentifier(AccessibilityID.builderError)
            if failure.canReload {
                Button("Reload the latest version") { isAskingToReload = true }
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.builderReload)
            }
            if let running = failure.running, running != blockingSession {
                runningLink(running)
            }
        }
    }

    private var saveLabel: String {
        if saver.isSaving { return "Saving…" }
        if model.target.isAdhoc { return "Start workout" }
        if model.target.isTemplate { return "Save workout" }
        if model.isEditing { return "Save changes" }
        if let days = model.days, days.count > 1 { return "Create on \(days.count) days" }
        return "Create workout"
    }

    private var saveButton: some View {
        // As in the web app: an edit that changes nothing, or no day at all, cannot be saved.
        let isOff =
            saver.isSaving || isSaved || (model.isEditing && !model.isDirty) || model.days?.isEmpty == true
            || blockingSession != nil
        return Button {
            save(isEmpty: false)
        } label: {
            Text(saveLabel)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? 0.5 : 1)
        .accessibilityIdentifier(AccessibilityID.builderSave)
    }

    // MARK: - Loading and saving

    private func load() async {
        guard let dependencies = session.dependencies else { return }
        await model.load(api: dependencies.api)
    }

    private func reload() {
        guard let dependencies = session.dependencies else { return }
        saver.failure = nil
        Task { await model.reload(api: dependencies.api) }
    }

    private func refuse(_ failure: PlanSaveModel.Failure) {
        saver.failure = failure
        refused()
        AccessibilityNotification.Announcement(failure.message).post()
    }

    /// - Parameter isEmpty: Start without the content of the form.
    private func save(isEmpty: Bool) {
        guard !saver.isSaving, let dependencies = session.dependencies, let units = model.units else { return }
        Keyboard.hide()
        if !isEmpty, let failure = blocked() {
            refuse(failure)
            return
        }
        let draft = isEmpty ? model.draft.emptied : model.draft
        do throws(PlanProblems) {
            if model.target.isTemplate {
                let workout = try draft.template(units: units, names: model.names)
                Task { await saveTemplate(workout, api: dependencies.api) }
            } else {
                let workout = try draft.workout(units: units, names: model.names)
                Task { await saveWorkout(workout, api: dependencies.api) }
            }
        } catch {
            refuse(PlanSaveModel.Failure(message: PlanProblems.heading, details: error.lines))
        }
    }

    private func saveWorkout(_ workout: ScheduledWorkout, api: APIClient) async {
        if model.target.isAdhoc {
            let body = StartAdhocBody(workout: workout, replaces: model.replaces)
            guard let logs = session.dependencies?.logs else { return }
            if let id = await saver.start(body, api: api, logs: logs, changes: changes) {
                isSaved = true
                changes.changed()
                startFlow?.sessionId = id
            }
        } else if let plan = model.plan {
            let reason = model.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = ReviseBody(
                expectedRevision: plan.revision, workout: workout, reason: reason.isEmpty ? nil : reason)
            if await saver.revise(plan.id, body, api: api, changes: changes) {
                isSaved = true
                changes.changed()
                dismiss()
            }
        } else {
            let body = CreateWorkoutBody(workout: workout, dates: model.days)
            if let created = await saver.create(body, api: api, changes: changes) {
                isSaved = true
                changes.changed()
                leave(after: created)
            }
        }
        announceFailure()
    }

    private func saveTemplate(_ workout: WorkoutDraft, api: APIClient) async {
        if let template = model.template {
            if await saver.updateTemplate(
                template.id, workout, loadedAt: template.updatedAt, api: api, changes: changes)
            {
                isSaved = true
                changes.changed()
                dismiss()
            }
        } else if let id = await saver.createTemplate(workout, api: api, changes: changes) {
            isSaved = true
            changes.changed()
            navigator.close(model.seed.map { AppRoute.newTemplateFrom($0) } ?? .newTemplate)
            navigator.open(.template(id))
        }
        announceFailure()
    }

    private func announceFailure() {
        guard let failure = saver.failure else { return }
        if !failure.details.isEmpty { refused() }
        AccessibilityNotification.Announcement(failure.message).post()
    }

    /// As the web app: one day opens the workout, several open the month of the first.
    private func leave(after created: PlannedDates) {
        guard case .create(let date) = model.target else { return }
        navigator.close(.newWorkout(date))
        if created.dates.count > 1 {
            navigator.openCalendar(.month, date: created.dates.first)
        } else if let id = created.ids.first {
            navigator.open(.workout(id))
        }
    }
}

enum Keyboard {
    @MainActor static func hide() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension SessionModel {
    /// Asks for the exercise database once, for the picker.
    func loadCatalog(into catalog: RemoteViewModel<CatalogViewData>) async {
        guard catalog.value == nil, case .signedIn(let userId, _) = state, let dependencies else { return }
        await catalog.load(userId: userId, api: dependencies.api)
    }
}
