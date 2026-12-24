import AdaptivKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The coach tokens: the new one shown once, the form and the list.
struct CoachAccessPage: View {
    @Environment(SessionModel.self) private var session
    @Environment(SettingsModel.self) private var model
    /// Holds a new token, in memory only.
    @State private var tokens = CoachTokensModel()
    @State private var asking: CoachTokenRow?

    var body: some View {
        // Leaving would lose the token that is on its way.
        SettingsScaffold(title: CoachAccessText.title, isLocked: tokens.isCreating) {
            Text(CoachTokenText.intro)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 8)
            SettingsData { view in
                let offered = view.coachScopes.compactMap(\.value)
                if let created = tokens.created {
                    NewCoachToken(created: created) { tokens.dismissToken() }
                        .id(created.id)
                }
                list(view.tokens)
                form(offered)
            }
        }
        .refreshesSettings()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        // A token is shown only while this page is.
        .onDisappear { tokens.dismissToken() }
        .task { follow() }
        .alert(
            CoachTokenText.revokeQuestion(asking?.label ?? ""),
            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
            presenting: asking
        ) { row in
            Button("Cancel", role: .cancel) {}
            Button(CoachTokenText.revoke, role: .destructive) { revoke(row.id) }
        }
    }

    @ViewBuilder private func list(_ all: [CoachToken]) -> some View {
        SectionTitle(title: CoachTokenText.heading)
            .padding(.top, 8)
        if let message = tokens.revokeMessage {
            NoticeView(tone: .error, text: message)
                .accessibilityIdentifier(AccessibilityID.coachTokenMessage)
        }
        if all.isEmpty {
            SettingsLine(title: CoachTokenText.empty, titleColor: Theme.muted)
        } else {
            ForEach(all.map(CoachTokenRow.init)) { row in
                tokenRow(row)
            }
        }
    }

    private func tokenRow(_ row: CoachTokenRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.label)
                    .font(.dm(17, .medium))
                    .foregroundStyle(row.isRevoked ? Theme.muted : Theme.foreground)
                if row.isRevoked {
                    Text(CoachTokenText.revokedChip).font(.dm(14, .semibold)).foregroundStyle(Theme.danger)
                }
                Text(row.scopes)
                Text(row.dates)
            }
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
            .accessibilityElement(children: .combine)
            if !row.isRevoked {
                SettingsLink(
                    title: tokens.revoking == row.id ? "Revoking…" : CoachTokenText.revoke, color: Theme.danger
                ) { asking = row }
                .disabled(model.isBusy)
                .accessibilityLabel("Revoke \(row.label)")
                .accessibilityIdentifier(AccessibilityID.coachTokenRevoke(row.id.uuidString.lowercased()))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func form(_ offered: [CoachScope]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: CoachTokenText.create)
                .padding(.top, 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(CoachTokenText.labelTitle).font(.dm(14)).foregroundStyle(Theme.muted)
                TextField(
                    CoachTokenText.labelPlaceholder,
                    text: Binding(get: { tokens.form.label }, set: { tokens.setLabel($0) })
                        .limited(to: CoachTokenForm.labelLimit)
                )
                .font(.dm(17))
                .autocorrectionDisabled()
                .frame(minHeight: 44)
                .overlay(alignment: .bottom) { Hairline() }
                .accessibilityLabel(CoachTokenText.labelTitle)
                .accessibilityIdentifier(AccessibilityID.coachTokenLabel)
                problem(tokens.problems.label)
            }
            Text(CoachTokenText.scopesTitle)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
                .padding(.top, 8)
            ForEach(offered, id: \.self) { scope in
                scopeRow(scope)
            }
            problem(tokens.problems.scopes)
            if let message = tokens.createMessage {
                NoticeView(tone: .error, text: message)
                    .accessibilityIdentifier(AccessibilityID.coachTokenMessage)
            }
            Button(tokens.isCreating ? CoachTokenText.creating : CoachTokenText.create) { create(offered) }
                .buttonStyle(.pill(.large))
                .disabled(model.isBusy)
                .padding(.top, 8)
                .accessibilityIdentifier(AccessibilityID.coachTokenCreate)
        }
    }

    @ViewBuilder private func problem(_ text: String?) -> some View {
        if let text {
            Text(text).font(.dm(14)).foregroundStyle(Theme.danger)
        }
    }

    private func scopeRow(_ scope: CoachScope) -> some View {
        let isChecked = tokens.form.isChecked(scope)
        return Button {
            tokens.toggle(scope)
        } label: {
            SettingsLine(title: scope.label, subtitle: scope.rawValue) {
                Icon.check.view(18)
                    .foregroundStyle(Theme.structureText)
                    .opacity(isChecked ? 1 : 0)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.coachTokenScope(scope.rawValue))
    }

    private func follow() {
        if case .signedIn(let userId, _) = session.state { tokens.follow(userId: userId) }
    }

    private func create(_ offered: [CoachScope]) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Keyboard.hide()
        follow()
        Task {
            announce(
                await tokens.create(offered: offered, userId: userId, dependencies: dependencies, settings: model))
        }
    }

    private func revoke(_ id: UUID) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            announce(await tokens.revoke(id, userId: userId, dependencies: dependencies, settings: model))
        }
    }

    private func announce(_ message: String?) {
        if let message { AccessibilityNotification.Announcement(message).post() }
    }
}

/// The token of the create that just answered. It is copied only by a tap, to this iPhone's clipboard,
/// which forgets it after 2 minutes.
private struct NewCoachToken: View {
    let created: CoachTokenCreated
    let dismiss: () -> Void
    @State private var isCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CoachTokenText.created(created.label))
                .font(.dm(16, .medium))
                .foregroundStyle(Theme.foreground)
            Text(created.token)
                .font(.footnote.monospaced())
                .foregroundStyle(Theme.foreground)
                .privacySensitive()
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.soft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityIdentifier(AccessibilityID.coachTokenValue)
            Button(CoachTokenText.copy, action: copy)
                .buttonStyle(.pill())
                .accessibilityIdentifier(AccessibilityID.coachTokenCopy)
            Text(isCopied ? CoachTokenText.copied : CoachTokenText.leaveHint)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            SettingsLink(title: CoachTokenText.dismiss, action: dismiss)
                .accessibilityIdentifier(AccessibilityID.coachTokenDismiss)
        }
        .padding(.bottom, 12)
    }

    private func copy() {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: created.token]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        isCopied = true
        AccessibilityNotification.Announcement(CoachTokenText.copied).post()
    }
}
