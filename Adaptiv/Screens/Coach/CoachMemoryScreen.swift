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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(CoachMemoryPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        Text(CoachMemoryPage.subtitle)
            .font(.app(.footnote, .semibold))
            .foregroundStyle(Theme.muted)
        if deleter.showsDeleted {
            NoticeView(tone: .info, text: CoachMemoryPage.deletedText)
                .accessibilityIdentifier(AccessibilityID.coachMemoryNotice)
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

    @ViewBuilder private func notes(_ page: CoachMemoryPage) -> some View {
        if page.groups.isEmpty {
            EmptyCard(title: CoachMemoryPage.emptyTitle, hint: CoachMemoryPage.emptyHint)
        }
        ForEach(page.groups) { group in
            VStack(alignment: .leading, spacing: 10) {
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
            .font(.app(.footnote))
            .foregroundStyle(Theme.muted)
    }

    private func retired(_ page: CoachMemoryPage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                showsRetired.toggle()
            } label: {
                HStack {
                    Text(page.retiredTitle)
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.structureText)
                    Spacer()
                    Image(systemName: showsRetired ? "chevron.down" : "chevron.forward")
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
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
        VStack(alignment: .leading, spacing: 8) {
            Text(note.title)
                .font(.app(.subheadline, .semibold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(note.body)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
            Text(note.meta)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            if let reason = note.retiredReason {
                Text(reason)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            if isConfirming {
                confirmation
            } else {
                Button(CoachMemoryPage.deleteLabel) { isConfirming = true }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(isBusy)
                    .accessibilityLabel(CoachMemoryPage.deleteAccessibilityLabel(note.title))
                    .accessibilityIdentifier(AccessibilityID.coachMemoryDelete(id))
            }
            if let failure {
                Text(failure)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.coachMemoryError)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CoachMemoryPage.confirmText)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { confirmationButtons }
                VStack(alignment: .leading, spacing: 8) { confirmationButtons }
            }
        }
    }

    @ViewBuilder private var confirmationButtons: some View {
        Button(role: .destructive, action: delete) {
            Text(isDeleting ? CoachMemoryPage.deletingLabel : CoachMemoryPage.confirmLabel)
                .foregroundStyle(Theme.danger)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(isBusy)
        .accessibilityIdentifier(AccessibilityID.coachMemoryConfirm(id))
        Button(CoachMemoryPage.keepLabel) { isConfirming = false }
            .buttonStyle(QuietButtonStyle())
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.coachMemoryKeep(id))
    }
}
