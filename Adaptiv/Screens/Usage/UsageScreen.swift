import AdaptivKit
import SwiftUI

/// What the app is used for: what was never used comes first.
struct UsageScreen: View {
    @Environment(SessionModel.self) private var session
    @State private var model = RemoteViewModel<UsageViewData>()
    @State private var source = UsageViewData.Source.app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .refreshable { await Task { await load() }.value }
        .screenBackground()
        .navigationTitle("Usage")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let value = model.value {
                ShareLink(item: UsagePage.text(value))
            }
        }
        .task { await load() }
    }

    @ViewBuilder private var content: some View {
        if let value = model.value {
            let page = UsagePage(value, source: source)
            Text(page.subtitle)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            Picker("Show", selection: $source) {
                Text("App").tag(UsageViewData.Source.app)
                Text("Server calls").tag(UsageViewData.Source.api)
                Text("Coach").tag(UsageViewData.Source.mcp)
            }
            .pickerStyle(.segmented)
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
            VStack(alignment: .leading, spacing: 8) {
                Text("\(title) (\(rows.count))")
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name).foregroundStyle(Theme.foreground)
                                Text(row.detail).font(.app(.footnote)).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Text("\(row.count)").monospacedDigit().foregroundStyle(Theme.foreground)
                        }
                        .font(.app(.subheadline))
                        .padding(.vertical, 8)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 16)
                .card()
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
