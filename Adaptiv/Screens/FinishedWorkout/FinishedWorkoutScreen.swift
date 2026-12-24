import AdaptivKit
import SwiftUI

/// The page of a finished workout: the web app's `sessions/[id]`. Kept in memory only.
struct FinishedWorkoutScreen: View {
    enum Tab: String, CaseIterable {
        case workout, garmin, insights, notes

        var title: String { rawValue.capitalized }
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(FinishedEdits.self) private var edits
    @State private var model: RemoteViewModel<FinishedWorkoutPage>
    @State private var tab = Tab.workout
    /// Big records to show before the page, right after Finish or when Garmin's recording came later.
    @State private var moments: Moments?
    /// The open exercise.
    @State private var openUnit: String?
    @State private var isResultsOpen = false
    @State private var sheet: ActionSheet?
    /// Why the workout cannot be saved as a general one.
    @State private var refusal: String?

    private let id: UUID

    private struct Moments {
        let records: [RecordMoment]
        let type: String
        let title: String
    }

    private enum ActionSheet: Identifiable {
        case editTime(FinishedActions.EditTime)
        case copy(String)

        var id: String {
            switch self {
            case .editTime: "editTime"
            case .copy: "copy"
            }
        }
    }

    init(id: UUID) {
        self.id = id
        // Worked out where it is fetched, once per answer: a recording has thousands of samples.
        _model = State(
            initialValue: RemoteViewModel(fetch: { api in
                FinishedWorkoutPage(try await api.read(ViewRequest.session(id)))
            }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop {
                    if let actions { menu(actions) }
                }
                content
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await refresh() }
        .screenBackground()
        .ownTop()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { moments != nil }, set: { if !$0 { moments = nil } })) {
            if let moments {
                RecordMomentsView(moments: moments.records, type: moments.type, title: moments.title) {
                    self.moments = nil
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .editTime(let editTime):
                EditTimeSheet(sessionId: id, editTime: editTime)
            case .copy(let text):
                CopyWorkoutSheet(sessionId: id, text: text) { new in
                    self.sheet = nil
                    changes.changed()
                    navigator.open(.session(new))
                }
            }
        }
        .alert(
            "Cannot save this workout",
            isPresented: Binding(get: { refusal != nil }, set: { if !$0 { refusal = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(refusal ?? "")
        }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .onDisappear { edits.notes(id)?.flush() }
    }

    private var actions: FinishedActions? {
        if case .finished(let workout)? = model.state.value { workout.actions } else { nil }
    }

    private func menu(_ actions: FinishedActions) -> some View {
        Menu {
            if let editTime = actions.editTime {
                Button {
                    sheet = .editTime(editTime)
                } label: {
                    Label("Edit time", systemImage: "clock")
                }
                .accessibilityIdentifier(AccessibilityID.finishedAction("editTime"))
            }
            Button {
                sheet = .copy(actions.copyText)
            } label: {
                Label("Copy workout", systemImage: "doc.on.doc")
            }
            .accessibilityIdentifier(AccessibilityID.finishedAction("copy"))
            if let template = actions.template {
                Button {
                    save(template)
                } label: {
                    Label("Save as a general workout", systemImage: "square.and.arrow.down")
                }
                .accessibilityIdentifier(AccessibilityID.finishedAction("template"))
            }
        } label: {
            CircleIcon(icon: .more)
        }
        .accessibilityLabel("Workout actions")
        .accessibilityIdentifier(AccessibilityID.finishedMenu)
    }

    /// Opens the builder filled in, so that it is checked and named before it is saved.
    private func save(_ template: FinishedActions.Template) {
        switch template {
        case .ready(let workout):
            navigator.open(.newTemplateFrom(TemplateSeed(sessionId: id, workout: workout)))
        case .refused(let message):
            refusal = message
        }
    }

    @ViewBuilder private var content: some View {
        let state = model.state
        if let page = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            switch page {
            case .running:
                EmptyCard(
                    title: "Workout in progress",
                    hint: "This workout is still running. Go back and open it again to continue.")
            case .finished(let workout):
                finished(workout)
            }
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func finished(_ workout: FinishedWorkout) -> some View {
        let color = WorkoutStyle.color(workout.header.type)
        PageTitle(
            icon: WorkoutStyle.icon(workout.header.type), color: color, title: workout.header.title,
            subtitle: [workout.header.when, workout.header.stateLine].compactMap { $0 }.joined(separator: ", "))
        .padding(.top, 14)
        UnderlineTabs(tabs: Self.tabs, selection: $tab).padding(.top, 12)
        switch tab {
        case .workout:
            FinishedWorkoutTab(
                workout: workout, openUnit: $openUnit, results: edits.results(id),
                isResultsOpen: $isResultsOpen, saveResults: { saveResults() })
        case .garmin: FinishedGarminTab(garmin: workout.garmin)
        case .insights: FinishedInsightsTab(content: workout.content, color: color)
        case .notes: FinishedNotesTab(model: edits.notes(id))
        }
    }

    private static let tabs: [(value: Tab, title: String)] = Tab.allCases.map { (value: $0, title: $0.title) }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        let marks = edits.marks(id)
        guard case .finished(let workout)? = await model.load(userId: userId, api: dependencies.api) else { return }
        edits.loaded(id, workout.actions, since: marks, api: dependencies.api, changes: changes)
        if RecordWatch.shared.takes(id, hasRecords: !workout.moments.isEmpty) {
            moments = Moments(records: workout.moments, type: workout.header.type, title: workout.header.title)
        }
    }

    private func saveResults() {
        guard let results = edits.results(id), let dependencies = session.dependencies else { return }
        Keyboard.hide()
        Task {
            await results.save(api: dependencies.api, changes: changes)
            if let status = results.resultsStatus {
                AccessibilityNotification.Announcement(status.text).post()
            }
        }
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }
}
