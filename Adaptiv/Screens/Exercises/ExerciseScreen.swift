import AdaptivKit
import SwiftUI

/// One exercise: the web app's `exercises/[id]` page. Kept in memory only.
struct ExerciseScreen: View {
    private struct PageKey: Hashable {
        let load: LoadKey
        let cursor: String?
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model: PagedViewModel<ExerciseDetailViewData>
    @State private var writer = ExerciseWriteModel()
    @State private var editing: ExerciseItem?
    /// Why the last archive or restore did not go through; cleared by the next action.
    @State private var message: String?

    init(id: UUID) {
        _model = State(initialValue: PagedViewModel(request: { .exercise(id, before: $0) }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop {
                    if let exercise = model.page.state.value?.exercise { menu(exercise) }
                }
                content
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        // A new page starts at the top.
        .id(model.cursor)
        .refreshable { await refresh() }
        .screenBackground()
        .ownTop()
        .sheet(item: $editing) { exercise in
            ExerciseFormSheet(exercise: exercise, writer: writer, send: { await send($0) }, saved: {})
        }
        .task(id: pageKey) {
            // A write of this screen has already read the exercise.
            if writer.takeLoaded(revision: pageKey?.load.revision), model.page.value != nil { return }
            await load()
        }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        let state = model.page.state
        if let view = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            header(view.exercise)
            if let message {
                NoticeView(tone: .error, text: message)
                    .padding(.top, 14)
                    .accessibilityIdentifier(AccessibilityID.exerciseError)
            }
            about(view.exercise)
            records(view)
            history(view)
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
            if model.cursor != nil { newestButton }
        } else {
            LoadingCards().padding(.top, 14)
        }
    }

    // MARK: - The exercise

    private func header(_ exercise: ExerciseItem) -> some View {
        let facts = [
            ExerciseText.label(exercise.category), exercise.equipment, exercise.archived ? "Archived" : nil,
        ].compactMap { $0 }
        return VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
                .font(.dm(28, .bold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(facts.joined(separator: ", "))
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
    }

    private func about(_ exercise: ExerciseItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(exercise.instructions ?? "No description")
                    .font(.dm(16))
                    .foregroundStyle(exercise.instructions == nil ? Theme.muted : Theme.foreground)
                if exercise.fromCatalog {
                    Text("From exercise database")
                        .font(.dm(14))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Hairline() }
            FactRow(label: "Primary muscles", value: ExerciseText.muscleList(exercise.primaryMuscles))
            FactRow(label: "Secondary muscles", value: ExerciseText.muscleList(exercise.secondaryMuscles))
            if let rest = exercise.defaultRestS {
                FactRow(label: "Default rest", value: "\(rest)s")
            }
        }
    }

    private func menu(_ exercise: ExerciseItem) -> some View {
        let verb = exercise.archived ? "Restore" : "Archive"
        return Menu {
            Button("Edit", systemImage: "pencil") {
                message = nil
                editing = exercise
            }
            .accessibilityLabel("Edit \(exercise.name)")
            .accessibilityIdentifier(AccessibilityID.exerciseEdit)
            Button(verb, systemImage: exercise.archived ? "arrow.uturn.backward" : "archivebox") {
                setArchived(exercise)
            }
            .accessibilityLabel("\(verb) \(exercise.name)")
            .accessibilityIdentifier(AccessibilityID.exerciseArchive)
        } label: {
            CircleIcon(icon: .more)
        }
        .disabled(writer.running != nil)
        .accessibilityLabel("Exercise actions")
        .accessibilityIdentifier("exercise.menu")
    }

    // MARK: - Records and history

    @ViewBuilder private func records(_ view: ExerciseDetailViewData) -> some View {
        switch ExerciseRecords(view) {
        case .unreadable:
            NoticeView(tone: .warning, text: ExerciseRecords.unreadableText).padding(.top, 24)
        case .lines(let lines):
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    SectionTitle(title: "Records", detail: "From your logged sets")
                    RecordLineList(lines: lines, group: "exercise")
                }
                .padding(.top, 24)
            }
        }
    }

    private func history(_ view: ExerciseDetailViewData) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "History").padding(.bottom, 4)
            switch ListPageContent(rowCount: view.history.count, isOlderPage: model.cursor != nil) {
            case .empty:
                EmptyCard(title: "You haven't logged this exercise yet.")
            case .noOlder:
                EmptyCard(title: "No older sessions")
                newestButton
            case .rows:
                rows(view)
                if let next = view.nextCursor {
                    pageButton("Older sessions", identifier: AccessibilityID.pageOlder) { model.show(next) }
                }
                if model.cursor != nil { newestButton }
                Text("Dates shown in \(view.timezone).")
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 14)
            }
        }
        .padding(.top, 24)
    }

    private func rows(_ view: ExerciseDetailViewData) -> some View {
        let summaries = view.history.map {
            ExerciseHistoryRowSummary($0, unit: view.unit, timeZone: view.timezone)
        }
        return VStack(spacing: 0) {
            ForEach(summaries) { summary in
                NavigationLink(value: AppRoute.session(summary.id)) {
                    ExerciseHistoryRow(summary: summary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(summary.accessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.exerciseSession(summary.id.uuidString.lowercased()))
            }
        }
    }

    private var newestButton: some View {
        pageButton("Newest sessions", identifier: AccessibilityID.pageNewest) { model.show(nil) }
    }

    private func pageButton(_ label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(label) {
            message = nil
            action()
        }
        .buttonStyle(.pill(.largeQuiet))
        .padding(.top, 14)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Loading and writing

    private var pageKey: PageKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return PageKey(load: LoadKey(userId: userId, revision: changes.revision), cursor: model.cursor)
    }

    private func setArchived(_ exercise: ExerciseItem) {
        message = nil
        Task {
            let outcome = await send(exercise.archived ? .restore(exercise.id) : .archive(exercise.id))
            if case .failed(let failure) = outcome {
                message = failure.userFacingError.message
                AccessibilityNotification.Announcement(failure.userFacingError.message).post()
            }
        }
    }

    private func send(_ write: ExerciseWrite) async -> ExerciseWriteModel.Outcome {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
            return .ignored
        }
        message = nil
        return await writer.perform(write, api: dependencies.api, changes: changes) {
            await model.load(userId: userId, api: dependencies.api) != nil
        }
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        _ = await model.load(userId: userId, api: dependencies.api)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        message = nil
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }
}

/// A session of the history: what was done, the notes and the top set.
private struct ExerciseHistoryRow: View {
    let summary: ExerciseHistoryRowSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(summary.title)
                .font(.dm(17, .semibold))
                .foregroundStyle(Theme.foreground)
            if let when = summary.when {
                Text(when).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            if summary.isIncomplete {
                Text("Incomplete").font(.dm(14, .semibold)).foregroundStyle(Theme.warn)
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(summary.sets.enumerated()), id: \.offset) { _, set in
                    Text(set)
                }
            }
            .font(.dm(16).monospacedDigit())
            .foregroundStyle(Theme.foreground)
            .padding(.top, 2)
            ForEach(Array(summary.notes.enumerated()), id: \.offset) { _, note in
                Text(note).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            Text(summary.topSet).font(.dm(14)).foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
    }
}
