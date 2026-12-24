import AdaptivKit
import SwiftUI

/// One imported Garmin activity: the web app's `activities/[id]` page. Kept in memory only.
struct ActivityScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model: RemoteViewModel<ActivityDetail>
    @State private var writer = ActivityLinkWriteModel()

    init(id: UUID) {
        // Worked out where it is fetched, once per answer: a long recording has thousands of samples.
        _model = State(
            initialValue: RemoteViewModel(fetch: { api in
                ActivityDetail(try await api.read(ViewRequest.activity(id)))
            }))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop()
                content
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .ownTop()
        .task(id: loadKey) {
            // A write of this screen has already read the activity.
            if !writer.takeLoaded(revision: loadKey?.revision) { await load() }
        }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        let state = model.state
        if let detail = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            header(detail)
            if !detail.newRecords.isEmpty {
                newRecords(detail)
            }
            GarminDetailsView(content: detail.garmin) {
                LinkedWorkoutSection(
                    state: detail.linking, running: writer.running, message: writer.message,
                    perform: { action in perform(action, on: detail.view) })
            }
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards().padding(.top, 14)
        }
    }

    private func header(_ detail: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            PageTitle(
                icon: WorkoutStyle.icon(detail.type), color: WorkoutStyle.color(detail.type), title: detail.title,
                subtitle: detail.subtitle)
            Text("\(detail.sport), source: Garmin")
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 14)
    }

    private func newRecords(_ detail: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(title: detail.newRecordsTitle, detail: "calculated by adaptiv")
            RecordLineList(lines: detail.newRecords, group: "new")
        }
        .padding(.top, 24)
    }

    private func perform(_ action: ActivityLinkAction, on view: ActivityViewData) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            await writer.perform(
                action, before: view, userId: userId, api: dependencies.api, activity: model, changes: changes)
            if let message = writer.message {
                AccessibilityNotification.Announcement(message).post()
            }
        }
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
