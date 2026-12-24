import AdaptivKit
import SwiftUI

/// The goal's milestones. An archived goal's are only shown.
struct GoalMilestonesSection: View {
    let page: GoalPage
    let isBusy: Bool
    let add: () -> Void
    let edit: (UUID) -> Void
    let delete: (GoalPage.Milestone) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Milestones")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            if page.milestones.isEmpty {
                Text(GoalPage.noMilestones)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(page.milestones) { milestone in
                        row(milestone)
                    }
                }
                .padding(.horizontal, 16)
                .card()
            }
            if !page.isArchived {
                Button("Add a milestone", action: add)
                    .buttonStyle(QuietButtonStyle())
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.milestoneAdd)
            }
        }
    }

    private func row(_ milestone: GoalPage.Milestone) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.name)
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.foreground)
                Text(milestone.detail)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
                if let notes = milestone.notes {
                    Text(notes)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                }
            }
            .accessibilityElement(children: .combine)
            if !page.isArchived {
                HStack(spacing: 8) {
                    if milestone.canEdit {
                        Button("Edit") { edit(milestone.id) }
                            .accessibilityLabel("Edit \(milestone.name)")
                            .accessibilityIdentifier(
                                AccessibilityID.milestoneEdit(milestone.id.uuidString.lowercased()))
                    }
                    Button("Delete") { delete(milestone) }
                        .accessibilityLabel("Delete \(milestone.name)")
                        .accessibilityIdentifier(
                            AccessibilityID.milestoneDelete(milestone.id.uuidString.lowercased()))
                }
                .buttonStyle(QuietButtonStyle())
                .disabled(isBusy)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
