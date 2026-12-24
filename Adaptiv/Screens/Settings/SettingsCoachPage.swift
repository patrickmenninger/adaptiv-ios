import AdaptivKit
import SwiftUI

/// The coach's three switches and the way to its access. A switch shows the server's value; turning on
/// automatic changes asks first, with the whole rule.
struct SettingsCoachPage: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(SettingsModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        SettingsScaffold(title: SettingsPage.coach.title) {
            SettingsData { view in
                row(.weeklyReview)
                row(.autoApply)
                row(.nutrition)
                NavigationLink(value: AppRoute.settingsPage(.coachAccess)) {
                    SettingsLine(title: CoachAccessText.title, subtitle: CoachAccessText.subtitle, height: 72) {
                        SettingsValue(text: CoachAccessText.active(view.tokens))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.coachAccess)
            }
        }
        .refreshesSettings()
        .popup(isPresented: $isConfirming, title: CoachSwitchNote.confirmTitle) {
            SettingsAutoApplyConfirmation { set(.autoApply, true) }
        }
    }

    @ViewBuilder private func row(_ kind: CoachSwitchKind) -> some View {
        if let isOn = model.isOn(kind) {
            SettingsLine(title: kind.rowTitle, subtitle: kind.rowSubtitle, height: 72) {
                HStack(spacing: 8) {
                    if model.switching == kind {
                        ProgressView().accessibilityLabel("Saving…")
                    }
                    Toggle(
                        kind.title,
                        // While the question is open the knob is on.
                        isOn: Binding(
                            get: { isOn || (kind.asksBeforeTurningOn && isConfirming) },
                            set: { choose(kind, $0, over: isOn) })
                    )
                    .labelsHidden()
                    .tint(Theme.primary)
                    .disabled(model.isBusy)
                    .accessibilityHint(kind.help)
                    .accessibilityIdentifier(AccessibilityID.coachSwitch(kind.rawValue))
                }
            }
            if let note = model.switchNotes[kind] {
                Text(note.text)
                    .font(.dm(14))
                    .foregroundStyle(note.isError ? Theme.danger : Theme.structureText)
                    .padding(.vertical, 6)
                    .accessibilityIdentifier(AccessibilityID.coachNote(kind.rawValue))
            }
        }
    }

    private func choose(_ kind: CoachSwitchKind, _ on: Bool, over isOn: Bool) {
        if kind.asksBeforeTurningOn && !isOn {
            isConfirming = on
        } else if on != isOn {
            set(kind, on)
        }
    }

    private func set(_ kind: CoachSwitchKind, _ on: Bool) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        Task {
            let message = await model.setSwitch(
                kind, on: on, userId: userId, dependencies: dependencies, changes: changes)
            if let message { AccessibilityNotification.Announcement(message).post() }
        }
    }
}

/// What turning on automatic changes allows.
private struct SettingsAutoApplyConfirmation: View {
    let confirm: () -> Void
    @Environment(\.closePopup) private var close

    var body: some View {
        let kind = CoachSwitchKind.autoApply
        VStack(alignment: .leading, spacing: 8) {
            Text(kind.help)
            ForEach(kind.bullets, id: \.self) { bullet in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•").accessibilityHidden(true)
                    Text(bullet)
                }
            }
            if let footnote = kind.footnote {
                Text(footnote)
            }
            Text(CoachSwitchNote.confirmText)
                .foregroundStyle(Theme.foreground)
            Button(CoachSwitchNote.confirmLabel) {
                confirm()
                close()
            }
            .buttonStyle(.pill(.large))
            .padding(.top, 6)
            .accessibilityIdentifier(AccessibilityID.coachConfirm)
            SettingsLink(title: CoachSwitchNote.cancelLabel) { close() }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(AccessibilityID.coachCancel)
        }
        .font(.dm(15))
        .foregroundStyle(Theme.muted)
    }
}
