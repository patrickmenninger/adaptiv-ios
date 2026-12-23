import AdaptivKit
import SwiftUI

/// The page of a finished workout, read-only: the web app's `sessions/[id]`. Kept in memory only.
struct FinishedWorkoutScreen: View {
    enum Tab: String, CaseIterable {
        case workout, garmin, insights, notes

        var title: String { rawValue.capitalized }
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: RemoteViewModel<FinishedWorkoutPage>
    @State private var tab = Tab.workout
    /// The open exercise or superset; nil opens the first.
    @State private var openUnit: String?

    init(id: UUID) {
        // Worked out where it is fetched, once per answer: a recording has thousands of samples.
        _model = State(
            initialValue: RemoteViewModel(fetch: { api in
                FinishedWorkoutPage(try await api.read(ViewRequest.session(id)))
            }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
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
                    hint: "Logging a workout comes in a later update. Log it in the web app for now.")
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
        header(workout.header)
        tabs
        switch tab {
        case .workout: FinishedWorkoutTab(workout: workout, openUnit: $openUnit)
        case .garmin: FinishedGarminTab(garmin: workout.garmin)
        case .insights: FinishedInsightsTab(content: workout.content)
        case .notes: FinishedNotesTab(workout: workout)
        }
        Text(workout.timezoneNote)
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
    }

    private func header(_ header: FinishedWorkout.Header) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ChipView(header.status, color: color(header.tone))
                .frame(maxWidth: .infinity)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: WorkoutStyle.symbol(header.type))
                    .font(.title)
                    .foregroundStyle(WorkoutStyle.color(header.type))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(header.title)
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    if let date = header.date {
                        Text(date)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func color(_ tone: FinishedWorkout.Tone) -> Color {
        switch tone {
        case .good: Theme.good
        case .warning: Theme.warn
        case .muted: Theme.muted
        }
    }

    // Not a segmented picker, which neither grows with the text nor is 44 points high.
    private var tabs: some View {
        let perRow = typeSize.isAccessibilitySize ? 2 : Tab.allCases.count
        return Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(Array(stride(from: 0, to: Tab.allCases.count, by: perRow)), id: \.self) { start in
                GridRow {
                    ForEach(Tab.allCases[start..<min(start + perRow, Tab.allCases.count)], id: \.self) { item in
                        tabButton(item)
                    }
                }
            }
        }
        .padding(4)
        .background(Theme.cell, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func tabButton(_ item: Tab) -> some View {
        let isSelected = tab == item
        return Button {
            tab = item
        } label: {
            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? Theme.onWorkout : Theme.foreground)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? Theme.structure : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.finishedTab(item.rawValue))
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, api: dependencies.api)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }
}
