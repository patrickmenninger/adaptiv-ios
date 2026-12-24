import AdaptivKit
import SwiftUI

/// A list read page by page: a page replaces the one before. It loads when shown, after a write, on
/// return to the foreground and on pull.
struct PagedListScreen<Page: Decodable & Sendable, Header: View, Rows: View>: View {
    private struct PageKey: Hashable {
        let load: LoadKey
        let cursor: String?
    }

    let title: String
    let model: PagedViewModel<Page>
    let texts: PagedListTexts
    let rowCount: (Page) -> Int
    let nextCursor: (Page) -> String?
    let footer: (Page) -> String
    /// A remark below the list.
    let note: (Page) -> String?
    /// What else a loaded page needs.
    let afterLoad: @MainActor (Page, String, APIClient) async -> Void
    /// Above the list, in every state.
    @ViewBuilder let header: () -> Header
    @ViewBuilder let rows: (Page) -> Rows

    // Not private, or the memberwise initializer would be.
    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header()
                content
            }
            .padding(16)
        }
        // A new page starts at the top.
        .id(model.cursor)
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: pageKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        let state = model.page.state
        if let page = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            list(page)
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
            if model.cursor != nil { newestButton }
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func list(_ page: Page) -> some View {
        switch ListPageContent(rowCount: rowCount(page), isOlderPage: model.cursor != nil) {
        case .empty:
            EmptyCard(title: texts.emptyTitle, hint: texts.emptyHint)
        case .noOlder:
            EmptyCard(title: texts.noOlderTitle)
            newestButton
        case .rows:
            VStack(spacing: 0) {
                rows(page)
            }
            .card()
            if let note = note(page) {
                Text(note)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            if let next = nextCursor(page) {
                pageButton(texts.older, identifier: AccessibilityID.pageOlder) { model.show(next) }
            }
            if model.cursor != nil { newestButton }
            let footerText = footer(page)
            if !footerText.isEmpty {
                Text(footerText)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var newestButton: some View {
        pageButton(texts.newest, identifier: AccessibilityID.pageNewest) { model.show(nil) }
    }

    private func pageButton(_ label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var pageKey: PageKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return PageKey(load: LoadKey(userId: userId, revision: changes.revision), cursor: model.cursor)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        if let page = await model.load(userId: userId, api: dependencies.api) {
            await afterLoad(page, userId, dependencies.api)
        }
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }
}

/// The line between two rows of a list card.
struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
    }
}
