import AdaptivKit
import SwiftUI

/// One coach switch. It shows the server's value, and asks first where the web app does.
struct CoachSwitchSection: View {
    let kind: CoachSwitchKind
    let model: SettingsModel
    let save: (Bool) -> Void
    // Not private, or the memberwise initializer would be.
    @State var isConfirming = false

    var body: some View {
        if let isOn = model.isOn(kind) {
            VStack(alignment: .leading, spacing: 8) {
                if let heading = kind.heading {
                    Text(heading)
                        .font(.app(.headline))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                }
                VStack(alignment: .leading, spacing: 8) {
                    row(isOn)
                    help
                    if isConfirming && !isOn { confirmation }
                    note
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
        }
    }

    private func row(_ isOn: Bool) -> some View {
        HStack(spacing: 12) {
            Text(kind.title)
                .font(.app(.body, .medium))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            if model.switching == kind {
                ProgressView()
                    .accessibilityLabel("Saving…")
            }
            Toggle(
                kind.title,
                // While the question is open the knob is on, as in the web app.
                isOn: Binding(get: { isOn || isConfirming }, set: { choose($0, over: isOn) })
            )
            .labelsHidden()
            .tint(Theme.structure)
            .disabled(model.isBusy)
            .accessibilityHint(kind.help)
            .accessibilityIdentifier(AccessibilityID.coachSwitch(kind.rawValue))
        }
        .frame(minHeight: 44)
    }

    private func choose(_ on: Bool, over isOn: Bool) {
        if kind.asksBeforeTurningOn && !isOn {
            isConfirming = on
        } else if on != isOn {
            save(on)
        }
    }

    private var help: some View {
        VStack(alignment: .leading, spacing: 4) {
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
        }
        .font(.app(.subheadline))
        .foregroundStyle(Theme.muted)
    }

    private var confirmation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CoachSwitchNote.confirmTitle)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(CoachSwitchNote.confirmText)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            Button(CoachSwitchNote.confirmLabel) {
                isConfirming = false
                save(true)
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(model.isBusy)
            .accessibilityIdentifier(AccessibilityID.coachConfirm)
            Button(CoachSwitchNote.cancelLabel) { isConfirming = false }
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityID.coachCancel)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private var note: some View {
        if let note = model.switchNotes[kind] {
            Text(note.text)
                .font(.app(.subheadline))
                .foregroundStyle(note.isError ? Theme.danger : Theme.structureText)
                .accessibilityIdentifier(AccessibilityID.coachNote(kind.rawValue))
        }
    }
}
