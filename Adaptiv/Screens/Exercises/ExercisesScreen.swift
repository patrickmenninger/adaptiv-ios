import AdaptivKit
import SwiftUI

/// The exercise library: the web app's `exercises` page. Kept in memory only.
struct ExercisesScreen: View {
    private struct PageKey: Hashable {
        let load: LoadKey
        let isArchivedShown: Bool
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    // A "page" is one of the two lists, so a late answer for the other one goes nowhere.
    @State private var model = PagedViewModel<ExercisesViewData>(
        request: { .exercises(includeArchived: $0 != nil) })
    @State private var writer = ExerciseWriteModel()
    @State private var isAdding = false
    @State private var notice: String?

    private var isArchivedShown: Bool { model.cursor != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your exercise library.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                archivedToggle
                if let notice {
                    NoticeView(tone: .info, text: notice)
                }
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Exercises")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    notice = nil
                    isAdding = true
                } label: {
                    Label("Add exercise", systemImage: "plus")
                }
                .disabled(writer.running != nil)
                .accessibilityIdentifier(AccessibilityID.exercisesAdd)
            }
        }
        .sheet(isPresented: $isAdding) {
            ExerciseFormSheet(
                exercise: nil, writer: writer, send: { await send($0) },
                saved: { announce("Exercise added.") },
                showArchived: { model.show("1") })
        }
        .task(id: pageKey) {
            // A write of this screen has already read the list.
            if writer.takeLoaded(revision: pageKey?.load.revision), model.page.value != nil { return }
            await load()
        }
        .onReturnToForeground { Task { await load() } }
    }

    private var archivedToggle: some View {
        Button {
            notice = nil
            model.show(isArchivedShown ? nil : "1")
        } label: {
            Label("Show archived", systemImage: isArchivedShown ? "checkmark.circle.fill" : "circle")
                .font(.app(.footnote, .medium))
                .foregroundStyle(isArchivedShown ? Theme.structureText : Theme.foreground)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Theme.soft, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isArchivedShown ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.exercisesArchived)
    }

    @ViewBuilder private var content: some View {
        let state = model.page.state
        if let view = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            list(view.exercises)
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func list(_ exercises: [ExerciseItem]) -> some View {
        if exercises.isEmpty {
            EmptyCard(
                title: "No exercises yet", hint: "Add the exercises you train, then use them in strength workouts.")
        } else {
            ForEach(ExerciseText.sections(exercises)) { section in
                VStack(alignment: .leading, spacing: 8) {
                    let count = Text("\(section.exercises.count)").font(.app(.footnote)).foregroundStyle(Theme.muted)
                    Text("\(section.title) \(count)")
                        .font(.app(.headline))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(section.exercises) { exercise in
                            if exercise.id != section.exercises.first?.id { RowDivider() }
                            row(exercise)
                        }
                    }
                    .card()
                }
            }
        }
    }

    private func row(_ exercise: ExerciseItem) -> some View {
        let summary = ExerciseRowSummary(exercise)
        return NavigationLink(value: AppRoute.exercise(exercise.id)) {
            ListRow(icon: .sportLifting, color: Theme.cLift, title: summary.title) {
                Text(summary.meta)
                if summary.isArchived {
                    ChipView("Archived", foreground: Theme.muted, background: Theme.cell)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(summary.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.exerciseRow(exercise.id.uuidString.lowercased()))
    }

    private var pageKey: PageKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return PageKey(load: LoadKey(userId: userId, revision: changes.revision), isArchivedShown: isArchivedShown)
    }

    private func send(_ write: ExerciseWrite) async -> ExerciseWriteModel.Outcome {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
            return .ignored
        }
        notice = nil
        return await writer.perform(write, api: dependencies.api, changes: changes) {
            await model.load(userId: userId, api: dependencies.api) != nil
        }
    }

    private func announce(_ text: String) {
        notice = text
        AccessibilityNotification.Announcement(text).post()
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        _ = await model.load(userId: userId, api: dependencies.api)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        notice = nil
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }
}
