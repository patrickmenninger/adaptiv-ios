import AdaptivKit
import SwiftUI
import UIKit

/// The web app's strength builder: a new workout on one or several days, or a planned one edited.
struct StrengthBuilderScreen: View {
    private struct RestTarget: Identifiable {
        let id: UUID
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(\.dismiss) private var dismiss
    @State private var model: StrengthBuilderModel
    @State private var saver = PlanSaveModel()
    // Kept while the builder is open, so that the database is asked for once.
    @State private var catalog = RemoteViewModel<CatalogViewData>()
    @State private var isPicking = false
    @State private var restTarget: RestTarget?
    /// Saved and on its way out: nothing is left to ask about.
    @State private var isSaved = false
    @State private var isAskingToReload = false

    init(target: StrengthBuilderModel.Target) {
        _model = State(initialValue: StrengthBuilderModel(target: target))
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
                Button("Done") { Self.hideKeyboard() }
            }
        }
        .toolbar(hidesTabBar ? .hidden : .automatic, for: .tabBar)
        .leaveGuard(isDirty: model.isDirty && !isSaved, isBusy: saver.isSaving)
        .task { await load() }
        .sheet(isPresented: $isPicking) {
            ExercisePickerSheet(
                library: model.library, catalog: catalog, loadCatalog: loadCatalog,
                add: { model.add($0) })
        }
        .sheet(item: $restTarget) { target in
            restSheet(target.id)
        }
        .alert("Discard your changes to this workout?", isPresented: $isAskingToReload) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard", role: .destructive) { reload() }
        } message: {
            Text("The latest version replaces what you changed here.")
        }
    }

    private var title: String {
        if case .edit = model.target { "Edit workout" } else { "New strength workout" }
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
        if let planning = model.planning {
            PlanDetailsFields(
                details: $model.draft.details, days: $model.days, dayError: $model.dayError,
                allowsSeveralDays: !model.isEditing, today: planning.today, weekStart: planning.weekStart,
                goals: model.goals, titleError: saver.failure == nil ? nil : problems.title,
                instructionsError: saver.failure == nil ? nil : problems.instructions)
        }
        exercises
        if model.isEditing {
            BuilderField(label: "Reason for change (your coach sees this)") {
                TextField("", text: $model.reason.limited(to: PlanDetails.reasonLimit))
                    .builderInput()
                    .accessibilityLabel("Reason for change")
                    .accessibilityIdentifier(AccessibilityID.builderReason)
            }
        }
        if let failure = saver.failure {
            failureCard(failure)
        }
        saveButton
    }

    /// The problems of the form as it is now, for the lines under its fields.
    private var problems: PlanProblems {
        do throws(PlanProblems) {
            _ = try model.draft.workout(unit: model.unit, names: model.names)
            return PlanProblems()
        } catch {
            return error
        }
    }

    private var exercises: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Exercises")
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            if model.draft.exercises.isEmpty {
                Text("No exercises yet. Add some below.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(Array(model.draft.exercises.enumerated()), id: \.element.key) { index, exercise in
                let key = exercise.key
                let library = model.exercise(exercise.exerciseId)
                ExerciseCard(
                    exercise: binding(to: exercise), number: index + 1, count: model.draft.exercises.count,
                    name: library?.name ?? "Unknown exercise", libraryRestS: library?.defaultRestS,
                    unit: model.unit,
                    editRest: {
                        Self.hideKeyboard()
                        restTarget = RestTarget(id: key)
                    },
                    move: { model.draft.moveExercise(key, by: $0) },
                    remove: { model.draft.removeExercise(key) })
            }
            Button {
                Self.hideKeyboard()
                isPicking = true
            } label: {
                Label("Add Exercise", systemImage: "plus")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.builderAddExercise)
        }
    }

    /// Bound by key, not by place: a field may still be asked after its exercise was removed.
    private func binding(to exercise: DraftExercise) -> Binding<DraftExercise> {
        Binding(
            get: { model.draft.exercises.first { $0.key == exercise.key } ?? exercise },
            set: { value in
                if let index = model.draft.exercises.firstIndex(where: { $0.key == exercise.key }) {
                    model.draft.exercises[index] = value
                }
            })
    }

    @ViewBuilder private func restSheet(_ key: UUID) -> some View {
        if let exercise = model.draft.exercises.first(where: { $0.key == key }) {
            let library = model.exercise(exercise.exerciseId)
            RestSheet(
                title: "\(library?.name ?? "Unknown exercise"): rest",
                seconds: exercise.effectiveRestS(libraryDefault: library?.defaultRestS)
            ) { seconds in
                if let index = model.draft.exercises.firstIndex(where: { $0.key == key }) {
                    model.draft.exercises[index].restS = String(seconds)
                }
            }
        }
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
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.builderReload)
            }
        }
    }

    private var saveLabel: String {
        if saver.isSaving { return "Saving…" }
        if model.isEditing { return "Save changes" }
        if let days = model.days, days.count > 1 { return "Create on \(days.count) days" }
        return "Create workout"
    }

    private var saveButton: some View {
        // As in the web app: an edit that changes nothing, or no day at all, cannot be saved.
        let isOff = saver.isSaving || isSaved || (model.isEditing && !model.isDirty) || model.days?.isEmpty == true
        return Button {
            save()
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

    private static func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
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

    private func loadCatalog() async {
        guard catalog.value == nil, case .signedIn(let userId, _) = session.state,
            let dependencies = session.dependencies
        else { return }
        await catalog.load(userId: userId, api: dependencies.api)
    }

    private func save() {
        guard !saver.isSaving, let dependencies = session.dependencies else { return }
        Self.hideKeyboard()
        let workout: ScheduledWorkout
        do throws(PlanProblems) {
            workout = try model.draft.workout(unit: model.unit, names: model.names)
        } catch {
            saver.failure = PlanSaveModel.Failure(message: PlanProblems.heading, details: error.lines)
            AccessibilityNotification.Announcement(PlanProblems.heading).post()
            return
        }
        Task {
            if let plan = model.plan {
                let reason = model.reason.trimmingCharacters(in: .whitespacesAndNewlines)
                let body = ReviseBody(
                    expectedRevision: plan.revision, workout: workout, reason: reason.isEmpty ? nil : reason)
                if await saver.revise(plan.id, body, api: dependencies.api, changes: changes) {
                    isSaved = true
                    changes.changed()
                    dismiss()
                }
            } else {
                let body = CreateWorkoutBody(workout: workout, dates: model.days)
                if let created = await saver.create(body, api: dependencies.api, changes: changes) {
                    isSaved = true
                    changes.changed()
                    leave(after: created)
                }
            }
            if let failure = saver.failure {
                AccessibilityNotification.Announcement(failure.message).post()
            }
        }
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
