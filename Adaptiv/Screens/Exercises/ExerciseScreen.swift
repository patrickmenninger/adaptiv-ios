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
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(16)
        }
        // A new page starts at the top.
        .id(model.cursor)
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Exercise")
        .navigationBarTitleDisplayMode(.inline)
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
            about(view.exercise)
            manage(view.exercise)
            records(view)
            history(view)
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
            if model.cursor != nil { newestButton }
        } else {
            LoadingCards()
        }
    }

    // MARK: - The exercise

    private func header(_ exercise: ExerciseItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(exercise.name)
                .font(.app(.title2, .heavy))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { chips(exercise) }
                VStack(alignment: .leading, spacing: 6) { chips(exercise) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func chips(_ exercise: ExerciseItem) -> some View {
        ChipView(ExerciseText.label(exercise.category), color: Theme.structureText)
        if let equipment = exercise.equipment {
            ChipView(equipment, foreground: Theme.muted, background: Theme.cell)
        }
        if exercise.archived {
            ChipView("Archived", color: Theme.warn)
        }
    }

    private func about(_ exercise: ExerciseItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "About") { EmptyView() }
            VStack(alignment: .leading, spacing: 10) {
                Text(exercise.instructions ?? "No description")
                    .font(.app(.subheadline))
                    .foregroundStyle(exercise.instructions == nil ? Theme.muted : Theme.foreground)
                if exercise.fromCatalog {
                    Text("From exercise database")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                }
                RowDivider()
                fact("Primary muscles", ExerciseText.muscleList(exercise.primaryMuscles))
                fact("Secondary muscles", ExerciseText.muscleList(exercise.secondaryMuscles))
                if let rest = exercise.defaultRestS {
                    fact("Default rest", "\(rest)s")
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
        }
        .accessibilityElement(children: .combine)
    }

    private func manage(_ exercise: ExerciseItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { manageButtons(exercise) }
                VStack(alignment: .leading, spacing: 8) { manageButtons(exercise) }
            }
            .disabled(writer.running != nil)
            if let message {
                NoticeView(tone: .error, text: message)
                    .accessibilityIdentifier(AccessibilityID.exerciseError)
            }
        }
    }

    @ViewBuilder private func manageButtons(_ exercise: ExerciseItem) -> some View {
        let verb = exercise.archived ? "Restore" : "Archive"
        Button("Edit") {
            message = nil
            editing = exercise
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel("Edit \(exercise.name)")
        .accessibilityIdentifier(AccessibilityID.exerciseEdit)
        Button(verb) { setArchived(exercise) }
            .buttonStyle(QuietButtonStyle())
            .accessibilityLabel("\(verb) \(exercise.name)")
            .accessibilityIdentifier(AccessibilityID.exerciseArchive)
    }

    // MARK: - Records and history

    @ViewBuilder private func records(_ view: ExerciseDetailViewData) -> some View {
        switch ExerciseRecords(view) {
        case .unreadable:
            NoticeView(tone: .warning, text: ExerciseRecords.unreadableText)
        case .lines(let lines):
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    SectionHeading(title: "Records") {
                        Text("From your logged sets")
                            .font(.app(.caption, .bold))
                            .foregroundStyle(Theme.muted2)
                    }
                    RecordLineList(lines: lines, group: "exercise")
                }
            }
        }
    }

    private func history(_ view: ExerciseDetailViewData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "History") { EmptyView() }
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
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func rows(_ view: ExerciseDetailViewData) -> some View {
        let summaries = view.history.map {
            ExerciseHistoryRowSummary($0, unit: view.unit, timeZone: view.timezone)
        }
        return VStack(spacing: 0) {
            ForEach(summaries) { summary in
                if summary.id != summaries.first?.id { RowDivider() }
                NavigationLink(value: AppRoute.session(summary.id)) {
                    ExerciseHistoryRow(summary: summary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(summary.accessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.exerciseSession(summary.id.uuidString.lowercased()))
            }
        }
        .card()
    }

    private var newestButton: some View {
        pageButton("Newest sessions", identifier: AccessibilityID.pageNewest) { model.show(nil) }
    }

    private func pageButton(_ label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button {
            message = nil
            action()
        } label: {
            Text(label)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(QuietButtonStyle())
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
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title
                    Spacer(minLength: 0)
                    incomplete
                }
                VStack(alignment: .leading, spacing: 4) {
                    title
                    incomplete
                }
            }
            if let when = summary.when {
                Text(when)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(summary.sets.enumerated()), id: \.offset) { _, set in
                    Text(set)
                }
            }
            .font(.app(.subheadline).monospacedDigit())
            .foregroundStyle(Theme.foreground)
            ForEach(Array(summary.notes.enumerated()), id: \.offset) { _, note in
                Text(note)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            Text(summary.topSet)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var title: some View {
        Text(summary.title)
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.foreground)
    }

    @ViewBuilder private var incomplete: some View {
        if summary.isIncomplete {
            ChipView("Incomplete", color: Theme.warn)
        }
    }
}
