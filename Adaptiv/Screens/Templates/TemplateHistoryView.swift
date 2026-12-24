import AdaptivKit
import SwiftUI

/// The planned copies from today on, and a page of past sessions.
struct TemplateHistoryView: View {
    let detail: TemplateDetail
    let isOlderPage: Bool
    /// Shows the sessions before a cursor, or the newest with nil.
    let page: (String?) -> Void
    @Environment(AppNavigator.self) var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            upcoming
            sessions
        }
    }

    private var upcoming: some View {
        card("Upcoming") {
            if detail.upcoming.isEmpty {
                note("Not planned on any day yet.")
            }
            ForEach(detail.upcoming) { item in
                row(open: .workout(item.id)) {
                    Text(item.date)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let status = item.status {
                        Text(status)
                            .font(.app(.caption))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }

    private var sessions: some View {
        card("Previous sessions") {
            if detail.sessions.isEmpty {
                note(isOlderPage ? "No older sessions." : "No sessions yet.")
            } else {
                ForEach(detail.sessions) { session in
                    row(open: .session(session.id)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.date)
                            Text(session.summary)
                                .font(.app(.caption))
                                .foregroundStyle(Theme.muted)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(session.status)
                            .font(.app(.caption, .semibold))
                            .foregroundStyle(Theme.structureText)
                    }
                }
                note("Times shown in \(detail.timezone).")
            }
            if let cursor = detail.nextCursor {
                pageButton("Older sessions", id: AccessibilityID.templateOlder) { page(cursor) }
            }
            if isOlderPage {
                pageButton("Newest sessions", id: AccessibilityID.templateNewest) { page(nil) }
            }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
    }

    private func row<Content: View>(open route: AppRoute, @ViewBuilder _ content: () -> Content) -> some View {
        Button {
            navigator.open(route)
        } label: {
            HStack(spacing: 8) {
                content()
            }
            .font(.app(.subheadline))
            .foregroundStyle(Theme.foreground)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pageButton(_ text: String, id: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.structureText)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier(id)
    }
}
