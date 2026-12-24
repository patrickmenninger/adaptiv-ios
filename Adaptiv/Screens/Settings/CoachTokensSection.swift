import AdaptivKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The web app's coach tokens: the new one shown once, the form and the list.
struct CoachTokensSection: View {
    let tokens: [CoachToken]
    let offered: [CoachScope]
    let model: CoachTokensModel
    let isBusy: Bool
    let create: () -> Void
    let revoke: (UUID) -> Void
    // Not private, or the memberwise initializer would be.
    @State var asking: CoachTokenRow? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(CoachTokenText.heading)
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                Text(CoachTokenText.intro)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            if let created = model.created {
                NewCoachTokenCard(created: created) { model.dismissToken() }
                    .id(created.id)
            }
            form
            list
        }
        .alert(
            CoachTokenText.revokeQuestion(asking?.label ?? ""),
            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
            presenting: asking
        ) { row in
            Button("Cancel", role: .cancel) {}
            Button(CoachTokenText.revoke, role: .destructive) { revoke(row.id) }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            BuilderField(label: CoachTokenText.labelTitle, error: model.problems.label) {
                TextField(
                    CoachTokenText.labelPlaceholder,
                    text: Binding(get: { model.form.label }, set: { model.setLabel($0) })
                        .limited(to: CoachTokenForm.labelLimit)
                )
                .autocorrectionDisabled()
                .builderInput()
                .accessibilityLabel(CoachTokenText.labelTitle)
                .accessibilityIdentifier(AccessibilityID.coachTokenLabel)
            }
            BuilderField(label: CoachTokenText.scopesTitle, error: model.problems.scopes) {
                ForEach(offered, id: \.self) { scope in
                    scopeRow(scope)
                }
            }
            if let message = model.createMessage {
                NoticeView(tone: .error, text: message)
                    .accessibilityIdentifier(AccessibilityID.coachTokenMessage)
            }
            Button(action: create) {
                Text(model.isCreating ? CoachTokenText.creating : CoachTokenText.create)
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.coachTokenCreate)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func scopeRow(_ scope: CoachScope) -> some View {
        let isChecked = model.form.isChecked(scope)
        return Button {
            model.toggle(scope)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isChecked ? Theme.structureText : Theme.muted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(scope.label)
                        .foregroundStyle(Theme.foreground)
                    Text(scope.rawValue)
                        .font(.app(.caption).monospaced())
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .font(.app(.subheadline))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.coachTokenScope(scope.rawValue))
    }

    @ViewBuilder private var list: some View {
        if let message = model.revokeMessage {
            NoticeView(tone: .error, text: message)
                .accessibilityIdentifier(AccessibilityID.coachTokenMessage)
        }
        if tokens.isEmpty {
            Text(CoachTokenText.empty)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(tokens.map(CoachTokenRow.init)) { row in
                    tokenRow(row)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    private func tokenRow(_ row: CoachTokenRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.label)
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.foreground)
                if row.isRevoked {
                    ChipView(CoachTokenText.revokedChip, color: Theme.danger)
                }
                Text(row.scopes)
                Text(row.dates)
            }
            .font(.app(.footnote))
            .foregroundStyle(Theme.muted)
            .accessibilityElement(children: .combine)
            if !row.isRevoked {
                Button(model.revoking == row.id ? "Revoking…" : CoachTokenText.revoke) { asking = row }
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.danger)
                    .frame(minHeight: 44)
                    .disabled(isBusy)
                    .accessibilityLabel("Revoke \(row.label)")
                    .accessibilityIdentifier(AccessibilityID.coachTokenRevoke(row.id.uuidString.lowercased()))
            }
        }
    }
}

/// The token of the create that just answered. It is copied only by a tap, to this iPhone's clipboard,
/// which forgets it after 2 minutes.
private struct NewCoachTokenCard: View {
    let created: CoachTokenCreated
    let dismiss: () -> Void
    @State private var isCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CoachTokenText.created(created.label))
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            Text(created.token)
                .font(.app(.footnote).monospaced())
                .foregroundStyle(Theme.foreground)
                .privacySensitive()
                .builderInput()
                .accessibilityIdentifier(AccessibilityID.coachTokenValue)
            Button(CoachTokenText.copy, action: copy)
                .buttonStyle(AccentButtonStyle())
                .accessibilityIdentifier(AccessibilityID.coachTokenCopy)
            Text(isCopied ? CoachTokenText.copied : CoachTokenText.leaveHint)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            Button(CoachTokenText.dismiss, action: dismiss)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityID.coachTokenDismiss)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func copy() {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: created.token]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
        isCopied = true
        AccessibilityNotification.Announcement(CoachTokenText.copied).post()
    }
}
