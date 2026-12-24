import AdaptivKit
import SwiftUI

/// The web app's Goals page: every goal by role and status, the finished ones folded away.
struct GoalsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model = GoalsModel()
    @State private var showsClosed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Goals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    navigator.open(.newGoal)
                } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel("New goal")
                }
                .accessibilityIdentifier(AccessibilityID.goalNew)
            }
        }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        Text(GoalListPage.subtitle)
            .font(.app(.footnote, .semibold))
            .foregroundStyle(Theme.muted)
        if let shown = model.state.content {
            if let error = model.state.error {
                savedNotice(error)
            }
            list(GoalListPage(shown.value))
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func list(_ page: GoalListPage) -> some View {
        if page.isEmpty {
            EmptyCard(title: GoalListPage.emptyTitle, hint: GoalListPage.emptyHint)
            Button("Create a goal") { navigator.open(.newGoal) }
                .buttonStyle(AccentButtonStyle())
                .frame(maxWidth: .infinity)
        }
        ForEach(page.sections) { section in
            VStack(alignment: .leading, spacing: 10) {
                Text(section.title)
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                ForEach(section.rows) { row in
                    GoalCard(row: row)
                }
            }
        }
        if !page.closed.isEmpty {
            closed(page)
        }
    }

    private func closed(_ page: GoalListPage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                showsClosed.toggle()
            } label: {
                HStack {
                    Text(page.closedTitle)
                        .font(.app(.headline))
                        .foregroundStyle(Theme.foreground)
                    Spacer()
                    Image(systemName: showsClosed ? "chevron.down" : "chevron.forward")
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsClosed ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(AccessibilityID.goalsClosed)
            if showsClosed {
                ForEach(page.closed) { row in
                    GoalCard(row: row)
                }
            }
        }
    }

    private func savedNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: "Showing saved data. \(error.message)")
            if error.isRetryable {
                Button("Try again", action: retry)
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, dependencies: dependencies, revision: changes.revision, force: force)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load(force: true) }.value
    }

    private func retry() {
        Task { await refresh() }
    }
}

/// One goal in the list.
private struct GoalCard: View {
    let row: GoalListPage.Row
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink(value: AppRoute.goal(row.id)) {
            VStack(alignment: .leading, spacing: 8) {
                heading
                Text(row.meta)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
                HStack(spacing: 6) {
                    ChipView(row.statusLabel, color: GoalStyle.statusColor(row.status))
                    ChipView(row.roleLabel, color: row.role == .secondary ? Theme.muted : Theme.structureText)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.goalRow(row.id.uuidString.lowercased()))
    }

    private var heading: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.typeLabel)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
                Text(row.name)
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let days = row.days {
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                    Text(days)
                        .font(.app(.title, .bold).monospacedDigit())
                        .foregroundStyle(Theme.structureText)
                    Text(row.daysUnit)
                        .font(.app(.caption2))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }
}

enum GoalStyle {
    static func statusColor(_ status: String) -> Color {
        switch status {
        case "active": Theme.good
        case "paused": Theme.warn
        case "completed": Theme.structureText
        default: Theme.muted
        }
    }
}
