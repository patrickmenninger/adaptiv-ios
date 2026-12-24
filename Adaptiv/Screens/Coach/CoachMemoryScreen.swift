import AdaptivKit
import SwiftUI

/// The notes the coach keeps, by category, each of which can be deleted. Only kept in memory.
struct CoachMemoryScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = RemoteViewModel<MemoryViewData>(request: .coachMemory)
    @State private var deleter = CoachMemoryDeleteModel()
    @State private var showsRetired = false

    var body: some View {
        PlainPage(title: CoachMemoryPage.title, subtitle: CoachMemoryPage.subtitle) {
            content.padding(.top, 18)
        }
        .refreshable { await refresh() }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        if deleter.showsDeleted {
            NoticeView(tone: .info, text: CoachMemoryPage.deletedText)
                .accessibilityIdentifier(AccessibilityID.coachMemoryNotice)
                .padding(.bottom, 14)
        }
        if let view = model.value {
            if let error = model.state.error {
                NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            }
            notes(CoachMemoryPage(view, hiding: deleter.gone))
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    private func notes(_ page: CoachMemoryPage) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            if page.groups.isEmpty {
                EmptyCard(title: CoachMemoryPage.emptyTitle, hint: CoachMemoryPage.emptyHint)
            }
            ForEach(page.groups) { group in
                VStack(alignment: .leading, spacing: 0) {
                    CoachHeading(group.title)
                    ForEach(group.notes) { note in
                        card(note)
                    }
                }
            }
            if !page.retired.isEmpty {
                retired(page)
            }
            Text(CoachMemoryPage.footnote)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
    }

    private func retired(_ page: CoachMemoryPage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                showsRetired.toggle()
            } label: {
                HStack {
                    Text(page.retiredTitle)
                        .font(.dm(16, .medium))
                        .foregroundStyle(Theme.foreground)
                    Spacer()
                    (showsRetired ? Icon.chevronUp : Icon.chevronDown).view(16)
                        .foregroundStyle(Theme.structureText)
                }
                .frame(minHeight: 48)
                .overlay(alignment: .bottom) { Hairline() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsRetired ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(AccessibilityID.coachMemoryRetired)
            if showsRetired {
                ForEach(page.retired) { note in
                    card(note)
                }
            }
        }
    }

    private func card(_ note: CoachMemoryPage.Note) -> some View {
        CoachMemoryCard(
            note: note, failure: deleter.failures[note.id], isDeleting: deleter.deleting == note.id,
            isBusy: deleter.deleting != nil, delete: { delete(note.id) })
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

    private func delete(_ id: UUID) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        let api = dependencies.api
        let memory = model
        Task {
            let message = await deleter.delete(id, api: api) { await memory.load(userId: userId, api: api) }
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
    }
}

/// One note. Deleting asks first, in the card, as the web app does.
private struct CoachMemoryCard: View {
    let note: CoachMemoryPage.Note
    let failure: String?
    let isDeleting: Bool
    /// Some note is being deleted.
    let isBusy: Bool
    let delete: () -> Void

    @State private var isConfirming = false

    private var id: String { note.id.uuidString.lowercased() }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(note.title)
                .font(.dm(16, .semibold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(note.body)
                .font(.dm(15))
                .foregroundStyle(Theme.foreground)
            Text(note.meta)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            if let reason = note.retiredReason {
                Text(reason)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
            if isConfirming {
                confirmation
            } else {
                SettingsLink(title: CoachMemoryPage.deleteLabel, color: Theme.danger) { isConfirming = true }
                    .disabled(isBusy)
                    .accessibilityLabel(CoachMemoryPage.deleteAccessibilityLabel(note.title))
                    .accessibilityIdentifier(AccessibilityID.coachMemoryDelete(id))
            }
            if let failure {
                Text(failure)
                    .font(.dm(15))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.coachMemoryError)
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CoachMemoryPage.confirmText)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { confirmationButtons }
                VStack(alignment: .leading, spacing: 8) { confirmationButtons }
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder private var confirmationButtons: some View {
        Button(role: .destructive, action: delete) {
            Text(isDeleting ? CoachMemoryPage.deletingLabel : CoachMemoryPage.confirmLabel)
                .foregroundStyle(Theme.danger)
        }
        .buttonStyle(.pill(.quiet))
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.coachMemoryConfirm(id))
        Button(CoachMemoryPage.keepLabel) { isConfirming = false }
            .buttonStyle(.pill(.quiet))
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.coachMemoryKeep(id))
    }
}
