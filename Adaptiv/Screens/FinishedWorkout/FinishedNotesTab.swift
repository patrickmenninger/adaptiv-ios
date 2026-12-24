import AdaptivKit
import SwiftUI

/// How the session felt, saved as it is changed: the web app's autosaving notes.
struct FinishedNotesTab: View {
    let model: FinishedNotesModel?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let model {
                LoggerNotesCard(
                    notes: model.autosave.value, edit: { change in model.edit(change) },
                    textLeft: { model.flush() })
                status(model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onDisappear { model?.flush() }
    }

    @ViewBuilder private func status(_ model: FinishedNotesModel) -> some View {
        switch model.autosave.status {
        case .idle:
            EmptyView()
        case .saving:
            line("Saving…", color: Theme.muted)
        case .saved:
            line("Saved", color: Theme.structureText)
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                line("Not saved", color: Theme.danger)
                Text(message)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
                Button("Try again") { model.flush() }
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.finishedNotesRetry)
            }
            .onAppear { AccessibilityNotification.Announcement("Not saved. \(message)").post() }
        }
    }

    private func line(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(color)
            .accessibilityIdentifier(AccessibilityID.finishedNotesStatus)
    }
}
