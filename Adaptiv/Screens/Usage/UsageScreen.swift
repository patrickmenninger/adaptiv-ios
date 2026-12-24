import AdaptivKit
import SwiftUI

/// What the app is used for: what was never used comes first.
struct UsageScreen: View {
    @Environment(SessionModel.self) private var session
    @State private var model = RemoteViewModel<UsageViewData>()
    @State private var source = UsageViewData.Source.app

    var body: some View {
        SettingsScaffold(title: "Usage", trailing: { share }, content: { content })
        .refreshable { await Task { await load() }.value }
        .task { await load() }
    }

    @ViewBuilder private var share: some View {
        if let value = model.value {
            ShareLink(item: UsagePage.text(value)) {
                Label("Share", systemImage: "square.and.arrow.up")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Theme.structureText)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let value = model.value {
            let page = UsagePage(value, source: source)
            Text(page.subtitle)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 8)
            FilterPills(
                options: [(UsageViewData.Source.app, "App"), (.api, "Server calls"), (.mcp, "Coach")],
                selection: $source)
            section("Never used", page.unused)
            section("Used", page.used)
            section("Rarely needed", page.rare)
        } else if let error = model.state.error {
            ErrorView(
                title: error.title, message: error.message,
                retry: error.isRetryable ? { Task { await load() } } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    @ViewBuilder private func section(_ title: String, _ rows: [UsagePage.Row]) -> some View {
        if !rows.isEmpty {
            SectionTitle(title: "\(title) (\(rows.count))")
                .padding(.top, 24)
            LazyVStack(spacing: 0) {
                ForEach(rows) { row in
                    SettingsLine(title: row.name, subtitle: row.detail, height: 52) {
                        Text("\(row.count)")
                            .font(.dm(17))
                            .monospacedDigit()
                            .foregroundStyle(Theme.foreground)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        // So that the page holds today's counts too.
        await Usage.send(dependencies.api)
        await model.load(userId: userId, api: dependencies.api)
    }
}
