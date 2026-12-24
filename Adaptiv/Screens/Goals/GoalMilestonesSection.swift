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
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Milestones").padding(.bottom, 4)
            if page.milestones.isEmpty {
                Text(GoalPage.noMilestones)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 8)
            }
            ForEach(page.milestones) { milestone in
                row(milestone)
            }
            if !page.isArchived {
                SettingsLink(title: "Add a milestone", action: add)
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.milestoneAdd)
            }
        }
        .padding(.top, 24)
    }

    private func row(_ milestone: GoalPage.Milestone) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.name)
                    .font(.dm(16, .semibold))
                    .foregroundStyle(Theme.foreground)
                Text(milestone.detail)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
                if let notes = milestone.notes {
                    Text(notes)
                        .font(.dm(15))
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if !page.isArchived {
                menu(milestone)
            }
        }
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func menu(_ milestone: GoalPage.Milestone) -> some View {
        Menu {
            if milestone.canEdit {
                Button("Edit", systemImage: "pencil") { edit(milestone.id) }
                    .accessibilityLabel("Edit \(milestone.name)")
                    .accessibilityIdentifier(AccessibilityID.milestoneEdit(milestone.id.uuidString.lowercased()))
            }
            Button("Delete", systemImage: "trash", role: .destructive) { delete(milestone) }
                .accessibilityLabel("Delete \(milestone.name)")
                .accessibilityIdentifier(AccessibilityID.milestoneDelete(milestone.id.uuidString.lowercased()))
        } label: {
            Icon.more.view(22)
                .foregroundStyle(Theme.muted)
                .frame(width: 44, height: 56)
                .contentShape(Rectangle())
        }
        .disabled(isBusy)
        .accessibilityLabel("Actions for \(milestone.name)")
    }
}
