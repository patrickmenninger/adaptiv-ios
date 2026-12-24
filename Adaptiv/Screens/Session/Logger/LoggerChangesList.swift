import AdaptivKit
import SwiftUI

/// "Changes from the plan": what will be recorded, each with Delete.
struct LoggerChangesList: View {
    let changes: [LogChange]
    let delete: (LogChange) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Changes from the plan")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(changes.enumerated()), id: \.element.id) { index, change in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(change.headline)
                            .font(.app(.subheadline, .medium))
                            .foregroundStyle(Theme.foreground)
                        if let reason = change.reason {
                            Text(reason)
                                .font(.app(.footnote))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier(AccessibilityID.loggerChange(index + 1))
                    if change.canDelete {
                        LoggerQuietButton(text: "Delete", color: Theme.danger) { delete(change) }
                            .accessibilityLabel("Delete \(change.headline)")
                            .accessibilityIdentifier(AccessibilityID.loggerChangeDelete(index + 1))
                    }
                }
                .padding(8)
                .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(12)
        .card()
    }
}
