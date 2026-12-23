import AdaptivKit
import SwiftUI

/// The web app's "My workouts": the general workouts, the archived ones on request.
struct TemplateListScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    // Everything is read at once, so that showing the archived ones needs no request.
    @State private var model = RemoteViewModel<TemplatesViewData>(request: .templates(includeArchived: true))
    @State private var showsArchived = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                page
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("My workouts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    navigator.open(.newTemplate)
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel("New workout")
                }
                .accessibilityIdentifier(AccessibilityID.templateNew)
            }
        }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var page: some View {
        Text("Saved workouts to plan on any day.")
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
        if let view = model.value {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. \(error.message)")
            }
            Toggle("Show archived", isOn: $showsArchived)
                .tint(Theme.structure)
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityID.templateShowArchived)
            list(TemplateList.rows(view, showsArchived: showsArchived))
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    @ViewBuilder private func list(_ rows: [TemplateList.Row]) -> some View {
        if rows.isEmpty {
            EmptyCard(title: TemplateList.emptyText(showsArchived: showsArchived))
            if !showsArchived {
                Button("Create a workout") { navigator.open(.newTemplate) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        } else {
            ForEach(rows) { row in
                rowButton(row)
            }
        }
    }

    private func rowButton(_ row: TemplateList.Row) -> some View {
        Button {
            navigator.open(.template(row.id))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: WorkoutStyle.symbol(row.type))
                    .font(.title3)
                    .foregroundStyle(WorkoutStyle.color(row.type))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.foreground)
                    Text(row.meta)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    if row.isArchived {
                        Text("Archived")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.warn)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .frame(minHeight: 56)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.templateRow(row.id.uuidString.lowercased()))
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
