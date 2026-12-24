import AdaptivKit
import SwiftUI
import UIKit

/// What every builder does around its content: loading, the fields around it, the question before
/// unsaved changes are lost, and saving: on one or several days, as an edit, as a general workout, or
/// by starting it.
struct BuilderShell<Draft: BuilderDraft, Stats: View, Content: View>: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    /// Only in the "Start workout" sheet.
    @Environment(StartFlow.self) private var startFlow: StartFlow?
    @Environment(\.dismiss) private var dismiss
    @Bindable private var model: BuilderModel<Draft>
    private let type: PlanType
    private let isEmpty: Bool
    private let addTitle: String
    private let addIdentifier: String
    private let startAdding: () -> Void
    private let blocked: () -> PlanSaveModel.Failure?
    private let refused: () -> Void
    private let stats: Stats
    private let content: Content

    @State private var saver = PlanSaveModel()
    /// Saved and on its way out: nothing is left to ask about.
    @State private var isSaved = false
    @State private var isAskingToReload = false
    @State private var isTyping = false
    @State private var titleSelection: TextSelection?
    @FocusState private var isNaming: Bool

    private static var top: String { "builder.top" }

    /// - Parameters:
    ///   - isEmpty: Nothing is in it yet, so there is nothing to save.
    ///   - add: The words of the button at the bottom.
    ///   - blocked: Why a save is not even tried, apart from the server's rules.
    ///   - refused: A save was refused, here or by the server.
    init(
        model: BuilderModel<Draft>, type: PlanType, isEmpty: Bool, add: String, addIdentifier: String,
        startAdding: @escaping () -> Void, blocked: @escaping () -> PlanSaveModel.Failure? = { nil },
        refused: @escaping () -> Void = {}, @ViewBuilder stats: () -> Stats, @ViewBuilder content: () -> Content
    ) {
        self.model = model
        self.type = type
        self.isEmpty = isEmpty
        addTitle = add
        self.addIdentifier = addIdentifier
        self.startAdding = startAdding
        self.blocked = blocked
        self.refused = refused
        self.stats = stats()
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // A plain stack, so that every part exists for VoiceOver.
                VStack(alignment: .leading, spacing: 0) {
                    PageTop {
                        if model.phase == .ready { saveButton }
                    }
                    .id(Self.top)
                    page
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            // What is wrong is said under the title.
            .onChange(of: saver.failure != nil) { _, hasFailed in
                if hasFailed { withAnimation { proxy.scrollTo(Self.top, anchor: .top) } }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.phase == .ready, !isTyping { addButton }
        }
        .watchesKeyboard($isTyping)
        .screenBackground()
        .ownTop()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        // The start sheet asks nothing before it is left.
        .leaveGuard(
            isDirty: model.isDirty && !isSaved && !model.target.isAdhoc, isBusy: saver.isSaving,
            title: model.isEditing || model.template != nil ? "Discard your changes?" : "Discard this workout?"
        )
        .interactiveDismissDisabled(saver.isSaving)
        .task { await load() }
        .task {
            if let api = session.dependencies?.api { await model.loadLast(api: api) }
        }
        .alert("Discard your changes to this workout?", isPresented: $isAskingToReload) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard", role: .destructive) { reload() }
        } message: {
            Text("The latest version replaces what you changed here.")
        }
    }

    @ViewBuilder private var page: some View {
        switch model.phase {
        case .loading:
            LoadingCards(count: 4).padding(.top, 20)
        case .failed(let error):
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { reload() } : nil)
                .padding(.top, 20)
        case .unsupported(let message, let hint):
            EmptyCard(title: message, hint: hint).padding(.top, 20)
        case .ready:
            form
        }
    }

    @ViewBuilder private var form: some View {
        titleRow.padding(.top, 14)
        if let failure = saver.failure {
            failureCard(failure).padding(.top, 14)
        }
        if let running = blockingSession {
            runningNotice(running).padding(.top, 14)
        }
        stats.padding(.top, 20).padding(.bottom, 16)
        if let planning = model.planning, !model.target.isTemplate, !model.target.isAdhoc {
            PlanDayFields(
                details: $model.draft.details, days: $model.days, dayError: $model.dayError,
                allowsSeveralDays: !model.isEditing, today: planning.today, weekStart: planning.weekStart,
                goals: model.goals)
        }
        content
        if model.target.isAdhoc, isEmpty { emptyButton }
        note
        if model.isEditing { reason }
        if case .adhoc(let replaceable) = model.target, !replaceable.isEmpty {
            todaysPlan(replaceable)
        }
    }

    private var titleRow: some View {
        HStack(spacing: 14) {
            WorkoutStyle.icon(type.rawValue).view(36).foregroundStyle(WorkoutStyle.color(type.rawValue))
            VStack(alignment: .leading, spacing: 1) {
                TextField(
                    text: $model.draft.details.title.limited(to: PlanDetails.titleLimit), selection: $titleSelection,
                    axis: .vertical
                ) {
                    Text("Name your workout").foregroundStyle(Theme.placeholder)
                }
                .font(.dm(28, .bold))
                .foregroundStyle(Theme.foreground)
                .lineLimit(1...3)
                .focused($isNaming)
                .submitLabel(.done)
                // Return ends the typing; a name has one line.
                .onChange(of: model.draft.details.title) { _, title in
                    guard title.contains(where: \.isNewline) else { return }
                    model.draft.details.title = title.filter { !$0.isNewline }
                    isNaming = false
                }
                .onChange(of: isNaming) {
                    let title = model.draft.details.title
                    if isNaming, model.isDefaultTitle, !title.isEmpty {
                        titleSelection = TextSelection(range: title.startIndex..<title.endIndex)
                    }
                }
                .accessibilityLabel("Workout name")
                .accessibilityIdentifier(AccessibilityID.builderTitle)
                Text(hint).font(.dm(15, .medium)).foregroundStyle(Theme.muted)
            }
        }
    }

    private var hint: String {
        switch model.target {
        case .create, .createTemplate: "New \(type == .strength ? "lifting" : "cardio") workout"
        case .edit: "Changes this day only"
        case .editTemplate: "Days already planned keep their version"
        case .adhoc: "Starts right away"
        }
    }

    private var note: some View {
        TextField(
            text: $model.draft.details.instructions.limited(to: PlanDetails.instructionsLimit), axis: .vertical
        ) {
            Text("Notes for the whole workout").foregroundStyle(Theme.placeholder)
        }
        .font(.dm(16))
        .lineLimit(1...12)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityLabel("Notes for the whole workout")
        .accessibilityIdentifier(AccessibilityID.builderInstructions)
    }

    private var reason: some View {
        TextField(text: $model.reason.limited(to: PlanDetails.reasonLimit), axis: .vertical) {
            Text("Reason for the change, for your coach").foregroundStyle(Theme.placeholder)
        }
        .font(.dm(16))
        .lineLimit(1...4)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityLabel("Reason for the change, for your coach")
        .accessibilityIdentifier(AccessibilityID.builderReason)
    }

    private var addButton: some View {
        Button {
            Keyboard.hide()
            startAdding()
        } label: {
            HStack(spacing: 10) {
                Icon.plus.view(22)
                Text(addTitle)
            }
        }
        .buttonStyle(.pill(.large))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 8)
        .accessibilityIdentifier(addIdentifier)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(alignment: .bottom) { BottomFade() }
    }

    /// Nothing can be started while a workout is running.
    private var blockingSession: UUID? {
        model.target.isAdhoc && !isSaved ? activeSession.value?.session?.id : nil
    }

    private func todaysPlan(_ replaceable: [StartRules.Replaceable]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today's plan")
                .font(.dm(18, .bold))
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
        Button("Start with nothing") { save(isEmpty: true) }
            .font(.dm(15, .semibold))
            .foregroundStyle(Theme.structureText)
            .frame(maxWidth: .infinity, minHeight: 44)
            .buttonStyle(.plain)
            .disabled(saver.isSaving || isSaved || blockingSession != nil)
            .padding(.bottom, 12)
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
        if model.target.isAdhoc { return "Start" }
        if let days = model.days, days.count > 1 { return "Save on \(days.count) days" }
        return "Save"
    }

    private var saveButton: some View {
        // An edit that changes nothing, or a new one without a name, a content or a day, cannot be saved.
        let isNameless = model.draft.details.title.allSatisfy(\.isWhitespace)
        let isOff =
            saver.isSaving || isSaved || isNameless || isEmpty
            || ((model.isEditing || model.template != nil) && !model.isDirty) || model.days?.isEmpty == true
            || blockingSession != nil
        return Button(saveLabel) { save(isEmpty: false) }
            .buttonStyle(.pill())
            .disabled(isOff)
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
        let draft = isEmpty ? model.draft.emptied : model.draft.forSaving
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
            navigator.close(model.seed.map { AppRoute.newTemplateFrom($0) } ?? .newTemplateType(type))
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
