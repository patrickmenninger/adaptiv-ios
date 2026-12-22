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
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Garmin activity")
        .navigationBarTitleDisplayMode(.inline)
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
            LoadingCards()
        }
    }

    private func header(_ detail: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(detail.title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(detail.subtitle)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { badges(detail) }
                VStack(alignment: .leading, spacing: 8) { badges(detail) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func badges(_ detail: ActivityDetail) -> some View {
        Image(systemName: WorkoutStyle.symbol(detail.type))
            .font(.title2)
            .foregroundStyle(WorkoutStyle.color(detail.type))
            .accessibilityHidden(true)
        ChipView(detail.sport, color: WorkoutStyle.color(detail.type))
        ChipView("Source: Garmin", foreground: Theme.muted, background: Theme.cell)
    }

    private func newRecords(_ detail: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading(title: detail.newRecordsTitle) {
                Text("calculated by adaptiv")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.muted2)
            }
            ForEach(detail.newRecords) { line in
                if line.id != detail.newRecords.first?.id { RowDivider() }
                recordRow(line)
            }
        }
    }

    private func recordRow(_ line: RecordLine) -> some View {
        HStack(spacing: 16) {
            Text(line.title)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 2) {
                Text(line.value)
                    .font(.body.weight(.heavy).monospacedDigit())
                if let note = line.note {
                    Text(note)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .foregroundStyle(Theme.foreground)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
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
