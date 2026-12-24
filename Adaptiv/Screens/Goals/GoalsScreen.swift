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
        PlainPage(title: "Goals", subtitle: GoalListPage.subtitle) {
            CircleButton(icon: .plus, label: "New goal", identifier: AccessibilityID.goalNew) {
                navigator.open(.newGoal)
            }
        } content: {
            content
        }
        .refreshable { await refresh() }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        if let shown = model.state.content {
            if let error = model.state.error {
                SettingsStaleNotice(
                    text: "Showing saved data. \(error.message)", retry: error.isRetryable ? { retry() } : nil)
            }
            list(GoalListPage(shown.value))
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards().padding(.top, 14)
        }
    }

    @ViewBuilder private func list(_ page: GoalListPage) -> some View {
        if page.isEmpty {
            EmptyCard(title: GoalListPage.emptyTitle, hint: GoalListPage.emptyHint)
            Button("Create a goal") { navigator.open(.newGoal) }
                .buttonStyle(.pill(.large))
        }
        ForEach(page.sections) { section in
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(title: section.title)
                ForEach(section.rows) { row in
                    GoalRow(row: row)
                }
            }
            .padding(.top, 24)
        }
        if !page.closed.isEmpty {
            closed(page)
        }
    }

    private func closed(_ page: GoalListPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                showsClosed.toggle()
            } label: {
                HStack {
                    Text(page.closedTitle)
                        .font(.dm(18, .bold))
                        .foregroundStyle(Theme.foreground)
                    Spacer()
                    (showsClosed ? Icon.chevronUp : Icon.chevronDown).view(16)
                        .foregroundStyle(Theme.structureText)
                }
                .frame(minHeight: 48)
                .overlay(alignment: .bottom) { Hairline() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsClosed ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(AccessibilityID.goalsClosed)
            if showsClosed {
                ForEach(page.closed) { row in
                    GoalRow(row: row)
                }
            }
        }
        .padding(.top, 24)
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
private struct GoalRow: View {
    let row: GoalListPage.Row
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationLink(value: AppRoute.goal(row.id)) {
            let layout =
                typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(.dm(17, .semibold))
                        .foregroundStyle(Theme.foreground)
                    Text([row.typeLabel, row.meta].joined(separator: "\n"))
                        .font(.dm(14))
                        .foregroundStyle(Theme.muted)
                    Text("\(row.statusLabel), \(row.roleLabel.lowercased())")
                        .font(.dm(14, .medium))
                        .foregroundStyle(GoalStyle.statusColor(row.status))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let days = row.days {
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                        Text(days)
                            .font(.dm(28, .light).monospacedDigit())
                            .foregroundStyle(Theme.foreground)
                        Text(row.daysUnit)
                            .font(.dm(13))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.goalRow(row.id.uuidString.lowercased()))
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
