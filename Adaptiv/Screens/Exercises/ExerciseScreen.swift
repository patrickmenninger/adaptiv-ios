import AdaptivKit
import SwiftUI

/// One exercise: its bests over the muscles it trains, its volume and each time it was done. Kept in memory only.
struct ExerciseScreen: View {
    private struct PageKey: Hashable {
        let load: LoadKey
        let cursor: String?
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: PagedViewModel<ExerciseDetailViewData>
    @State private var writer = ExerciseWriteModel()
    @State private var editing: ExerciseItem?
    /// Why the last archive or restore did not go through; cleared by the next action.
    @State private var message: String?
    @State private var showsAll = false
    @State private var isOnSky = true

    init(id: UUID) {
        _model = State(initialValue: PagedViewModel(request: { .exercise(id, before: $0) }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    buttons
                    if let page { top(page) }
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 20)
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 22)
                    .padding(.top, 24)
                    .padding(.bottom, 24)
                    .background(
                        Theme.bg, in: UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous))
            }
        }
        // A new page starts at the top.
        .id(model.cursor)
        .refreshable { await refresh() }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 300 } action: { isOnSky = $1 }
        .background {
            // Blue above the sheet, also when the page is pulled down; the sheet goes on below.
            VStack(spacing: 0) {
                Sky()
                Theme.bg
            }
            .ignoresSafeArea()
        }
        .topOnSky(isOnSky)
        .ownTop()
        .sheet(item: $editing) { exercise in
            ExerciseFormSheet(exercise: exercise, writer: writer, send: { await send($0) })
        }
        .task(id: pageKey) {
            // A write of this screen has already read the exercise.
            if writer.takeLoaded(revision: pageKey?.load.revision), model.page.value != nil { return }
            await load()
        }
        .onReturnToForeground { Task { await load() } }
    }

    private var page: ExercisePage? { model.page.state.value.map { ExercisePage($0) } }

    // MARK: - The blue top

    private var buttons: some View {
        HStack {
            Button { dismiss() } label: { onSky(.chevronLeft) }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("page.back")
            Spacer()
            if let exercise = model.page.state.value?.exercise { menu(exercise) }
        }
    }

    private func onSky(_ icon: Icon) -> some View {
        icon.view(22)
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(.white.opacity(0.15), in: Circle())
            .contentShape(Circle())
    }

    @ViewBuilder private func top(_ page: ExercisePage) -> some View {
        HStack(spacing: 14) {
            Icon.sportLifting.view(36).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 3) {
                Text(page.name)
                    .font(.dm(30, .bold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                if !page.detail.isEmpty {
                    Text(page.detail).font(.dm(15, .medium)).foregroundStyle(Theme.skyText)
                }
            }
        }
        .padding(.top, 14)
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(page.bests) { best in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Text(best.value).font(.dm(34)).foregroundStyle(.white)) \(Text(best.unit).font(.dm(15)).foregroundStyle(Theme.skyText))")
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(best.label).font(.dm(14)).foregroundStyle(Theme.skyText)
                    }
                    .accessibilityElement(children: .combine)
                }
                if page.bests.isEmpty {
                    Text(page.recordsFailed ? "Records could not be loaded" : "No records yet")
                        .font(.dm(15))
                        .foregroundStyle(Theme.skyText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                figure(BodyFigure.front, page)
                figure(BodyFigure.back, page)
            }
            .accessibilityElement()
            .accessibilityLabel(page.spokenMuscles)
        }
        .padding(.top, 18)
    }

    private func figure(_ regions: [BodyFigure.Region], _ page: ExercisePage) -> some View {
        BodyFigureView(regions: regions, base: .white.opacity(0.12), line: Theme.skyBottom) {
            .white.opacity(page.strength($0))
        }
        .frame(width: 82, height: 200)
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
            onSky(.more)
        }
        .disabled(writer.running != nil)
        .accessibilityLabel("Exercise actions")
        .accessibilityIdentifier("exercise.menu")
    }

    // MARK: - The sheet

    @ViewBuilder private var content: some View {
        let state = model.page.state
        if let page {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)").padding(.bottom, 14)
            }
            if let message {
                NoticeView(tone: .error, text: message)
                    .padding(.bottom, 14)
                    .accessibilityIdentifier(AccessibilityID.exerciseError)
            }
            // An older page is about its own times only.
            if model.cursor == nil, let graph = page.graph {
                ExerciseGraphView(graph: graph).padding(.bottom, 24)
            }
            history(page)
            if let instructions = page.instructions {
                SectionTitle(title: "How to do it").padding(.top, 24).padding(.bottom, 6)
                Text(instructions).font(.dm(16)).foregroundStyle(Theme.foreground)
            }
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
            if model.cursor != nil { newestButton }
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func history(_ page: ExercisePage) -> some View {
        let isOlder = model.cursor != nil
        let shown = showsAll || isOlder ? page.times : Array(page.times.prefix(ExercisePage.shownTimes))
        SectionTitle(title: "History", detail: isOlder || shown.count < 2 ? nil : "last \(shown.count) times")
            .padding(.bottom, 4)
        switch ListPageContent(rowCount: page.times.count, isOlderPage: isOlder) {
        case .empty:
            Text("You haven't done this exercise yet.")
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.vertical, 8)
        case .noOlder:
            EmptyCard(title: "No older sessions")
            newestButton
        case .rows:
            ExerciseHistoryList(times: shown) { navigator.open(.session($0)) }
            if shown.count < page.times.count {
                pageButton("Show all \(page.times.count)", identifier: "exercise.showAll") { showsAll = true }
            } else if let next = model.page.state.value?.nextCursor {
                pageButton("Older sessions", identifier: AccessibilityID.pageOlder) { model.show(next) }
            }
            if isOlder { newestButton }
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
