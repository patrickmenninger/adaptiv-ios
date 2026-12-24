import AdaptivKit
import SwiftUI

/// The saved workouts and the exercises: two tabs, their filters, and one search over both.
struct WorkoutsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    // Everything is read at once, so that a filter, the archive and the search need no request.
    @State private var templates = RemoteViewModel<TemplatesViewData>(request: .templates(includeArchived: true))
    @State private var exercises = RemoteViewModel<ExercisesViewData>(request: .exercises(includeArchived: true))
    @State private var writer = ExerciseWriteModel()
    @State private var search: LibrarySearch
    @State private var isChoosingType = false
    @State private var isAddingExercise = false
    @State private var notice: String?

    init(tab: LibrarySearch.Tab = .workouts) {
        _search = State(initialValue: LibrarySearch(tab: tab))
    }

    var body: some View {
        VStack(spacing: 4) {
            UnderlineTabs(tabs: Self.tabs, selection: $search.tab, fills: true)
            filters
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let notice { NoticeView(tone: .info, text: notice).padding(.bottom, 8) }
                    switch search.tab {
                    case .workouts: workoutList
                    case .exercises: exerciseList
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await refresh() }
        }
        .padding(.horizontal, 22)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
        .screenBackground()
        .ownTop()
        .popup(isPresented: $isChoosingType, title: "New workout", subtitle: "Choose a type") {
            TypeChoice { navigator.open(.newTemplateType($0)) }
        }
        .sheet(isPresented: $isAddingExercise) {
            ExerciseFormSheet(
                exercise: nil, writer: writer, send: { await send($0) },
                saved: { announce("Exercise added.") },
                showArchived: { search.exerciseFilter = .archived })
        }
        .task(id: loadKey) {
            // A write of this screen has already read the exercises.
            let hasExercises = writer.takeLoaded(revision: loadKey?.revision) && exercises.value != nil
            await load(exercisesToo: !hasExercises)
        }
        .onReturnToForeground { Task { await load() } }
        .onChange(of: search.tab) { _, tab in
            notice = nil
            Usage.count(tab == .workouts ? .workouts : .exercises)
        }
    }

    // MARK: - Filters, search and the plus

    private static let tabs: [(value: LibrarySearch.Tab, title: String)] =
        LibrarySearch.Tab.allCases.map { (value: $0, title: $0.title) }
    private static let workoutFilters: [(value: LibrarySearch.WorkoutFilter, title: String)] =
        LibrarySearch.WorkoutFilter.allCases.map { (value: $0, title: $0.title) }
    private static let exerciseFilters: [(value: LibrarySearch.ExerciseFilter, title: String)] = {
        var filters: [(value: LibrarySearch.ExerciseFilter, title: String)] = [(value: .all, title: "All")]
        for (category, title) in LibrarySearch.ExerciseFilter.categories {
            filters.append((value: .category(category), title: title))
        }
        filters.append((value: .archived, title: "Archived"))
        return filters
    }()

    @ViewBuilder private var filters: some View {
        switch search.tab {
        case .workouts:
            FilterPills(options: Self.workoutFilters, selection: $search.workoutFilter)
        case .exercises:
            FilterPills(options: Self.exerciseFilters, selection: $search.exerciseFilter)
        }
    }

    private var bottom: some View {
        HStack(spacing: 10) {
            SearchField(prompt: "Search \(search.tab.title.lowercased())", text: $search.query)
            Button {
                Keyboard.hide()
                notice = nil
                switch search.tab {
                case .workouts: isChoosingType = true
                case .exercises: isAddingExercise = true
                }
            } label: {
                Icon.plus.view(24)
                    .foregroundStyle(Theme.onPrimary)
                    .frame(width: 54, height: 54)
                    .background(Theme.primary, in: Circle())
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 8)
            }
            .buttonStyle(.plain)
            .disabled(writer.running != nil)
            .accessibilityLabel(search.tab == .workouts ? "New workout" : "New exercise")
            .accessibilityIdentifier(AccessibilityID.libraryAdd)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(alignment: .bottom) { BottomFade() }
    }

    // MARK: - Lists

    @ViewBuilder private var workoutList: some View {
        if let view = templates.value {
            staleNotice(templates.state.error)
            let rows = search.workouts(view)
            if rows.isEmpty { nothing(search.query.isEmpty ? "No workouts here yet" : "Nothing found") }
            ForEach(rows) { row in
                Button {
                    navigator.open(.template(row.id))
                } label: {
                    LibraryRow(title: row.title, detail: row.detail) {
                        WorkoutStyle.icon(row.type).view(28).foregroundStyle(WorkoutStyle.color(row.type))
                    } trailing: {
                        if let length = row.length {
                            Text(length).font(.dm(15)).foregroundStyle(Theme.muted)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.templateRow(row.id.uuidString.lowercased()))
            }
        } else {
            waiting(templates.state.error)
        }
    }

    @ViewBuilder private var exerciseList: some View {
        if let view = exercises.value {
            staleNotice(exercises.state.error)
            let items = search.exercises(view)
            if items.isEmpty { nothing(search.query.isEmpty ? "No exercises here yet" : "Nothing found") }
            ForEach(items) { item in
                Button {
                    navigator.open(.exercise(item.id))
                } label: {
                    LibraryRow(title: item.name, detail: ExerciseText.detail(item)) {
                        LastTime(set: item.last, unit: view.unit)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.exerciseRow(item.id.uuidString.lowercased()))
            }
        } else {
            waiting(exercises.state.error)
        }
    }

    @ViewBuilder private func staleNotice(_ error: UserFacingError?) -> some View {
        if let error { NoticeView(tone: .warning, text: "Could not refresh. \(error.message)").padding(.vertical, 8) }
    }

    @ViewBuilder private func waiting(_ error: UserFacingError?) -> some View {
        if let error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 5)
        }
    }

    /// With a way to where the search does find something.
    private func nothing(_ title: String) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.dm(18, .semibold)).foregroundStyle(Theme.foreground)
            if !search.query.isEmpty {
                if let place = search.elsewhere(templates.value, exercises.value) {
                    link(place.text) { search.open(place) }
                } else {
                    link("Clear search") { search.query = "" }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private func link(_ text: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.dm(16, .semibold))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
    }

    // MARK: - Loading and adding

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load(exercisesToo: Bool = true) async {
        guard case .signedIn(let userId, _) = session.state, let api = session.dependencies?.api else { return }
        async let workouts = templates.load(userId: userId, api: api)
        if exercisesToo { await exercises.load(userId: userId, api: api) }
        _ = await workouts
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        notice = nil
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }

    private func send(_ write: ExerciseWrite) async -> ExerciseWriteModel.Outcome {
        guard case .signedIn(let userId, _) = session.state, let api = session.dependencies?.api else {
            return .ignored
        }
        notice = nil
        return await writer.perform(write, api: api, changes: changes) {
            await exercises.load(userId: userId, api: api) != nil
        }
    }

    private func announce(_ text: String) {
        notice = text
        AccessibilityNotification.Announcement(text).post()
    }
}

/// A row of a library list: what it is, and something short on the right.
struct LibraryRow<Leading: View, Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dm(17, .semibold)).foregroundStyle(Theme.foreground)
                Text(detail).font(.dm(14)).foregroundStyle(Theme.muted)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, 11)
        .frame(minHeight: 66)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

extension LibraryRow where Leading == EmptyView {
    init(title: String, detail: String, @ViewBuilder trailing: () -> Trailing) {
        self.init(title: title, detail: detail, leading: { EmptyView() }, trailing: trailing)
    }
}

/// "80 kg × 6, last time" of an exercise.
struct LastTime: View {
    let set: LastSet?
    /// Nil when the profile could not be read.
    let unit: WeightUnit?

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if let set, let unit {
                Text(set.text(unit)).font(.dm(15, .medium)).foregroundStyle(Theme.foreground)
                Text("last time").font(.dm(13)).foregroundStyle(Theme.muted)
            } else if unit != nil {
                Text("Not done yet").font(.dm(14)).foregroundStyle(Theme.muted)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// The rounded search bar that floats over a list.
struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var identifier = AccessibilityID.librarySearch

    var body: some View {
        HStack(spacing: 10) {
            Icon.search.view(20).foregroundStyle(Theme.structureText)
            TextField(text: $text) { Text(prompt).foregroundStyle(Theme.muted) }
                .font(.dm(16))
                .foregroundStyle(Theme.foreground)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel(prompt)
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Icon.close.view(16)
                        .foregroundStyle(Theme.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, text.isEmpty ? 16 : 4)
        .frame(minHeight: 54)
        .background(Theme.sheet, in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
        .shadow(color: .black.opacity(0.1), radius: 12, y: 8)
    }
}
