import AdaptivKit
import SwiftUI

/// Its kind and state, the first blocker, why the coach suggests it and the policy check.
struct ProposalIntro: View {
    let page: ProposalPage
    // Not private, or the memberwise initializer would be.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 14) {
                heading
                if let notice = page.blockerNotice {
                    NoticeView(tone: .warning, text: "\(notice.blocker) \(notice.consequence)")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                PlanReviewHeading(text: ProposalPage.rationaleTitle)
                Text(page.rationale)
                    .font(.dm(16))
                    .foregroundStyle(Theme.foreground)
            }
            VStack(alignment: .leading, spacing: 6) {
                PlanReviewHeading(text: ProposalPage.policyTitle)
                if page.isPending {
                    muted(ProposalPage.policyHint)
                }
                policy
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var heading: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(page.classification)
                .font(.dm(14, .semibold))
                .foregroundStyle(page.isMinor ? Theme.info : Theme.warn)
            // One text, so that a long line wraps as a sentence.
            Text("\(page.status) \(Text(page.proposed).foregroundStyle(Theme.muted))")
                .font(.dm(15))
                .foregroundStyle(Theme.foreground)
        }
    }

    private var policy: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(
                "\(ProposalPage.policyIntro)\(Text(page.classification).bold().foregroundStyle(Theme.foreground))."
            )
            .font(.dm(15))
            .foregroundStyle(Theme.muted)
            .padding(.bottom, 6)
            if page.rules.isEmpty {
                muted(ProposalPage.noRulesText)
            }
            ForEach(page.rules) { rule in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Text(rule.outcome).fontWeight(.semibold)): \(rule.label)")
                        .font(.dm(15))
                        .foregroundStyle(Theme.foreground)
                    muted(rule.reason)
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Hairline() }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.dm(15))
            .foregroundStyle(Theme.muted)
    }
}

/// Before and after. Its parts are rows of the stack around it.
struct ProposalChanges: View {
    let changes: ProposalPage.Changes
    @Binding var expanded: Set<CalendarDate>

    var body: some View {
        switch changes {
        case .invalid(let text):
            NoticeView(tone: .error, text: text)
        case .revise(let items):
            ForEach(items) { item in
                ProposalItemCard(item: item)
            }
        case .remove(let removal):
            ProposalRemovalCard(removal: removal)
        case .create(let count, let weeks):
            Text(count)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 6)
            PlanWeekList(weeks: weeks, expanded: $expanded)
        case .unknown:
            NoticeView(tone: .warning, text: ProposalPage.unknownChangesText)
        }
    }
}

/// One revised workout.
private struct ProposalItemCard: View {
    let item: ProposalPage.Item

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                CoachLink(title: item.title, route: .workout(item.id))
                Text(item.date)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
            if item.showsNoChange {
                Text(ProposalPage.noChangeText)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(Array(item.changes.enumerated()), id: \.offset) { change in
                row(change.element)
            }
            if let replacement = item.replacement {
                outline("Before", replacement.before)
                outline("After", replacement.after)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func row(_ change: ProposalDiff.Item.Change) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(change.label)
                .fontWeight(.semibold)
            Text("\(Text("Before: ").foregroundStyle(Theme.muted))\(change.before)")
            Text("\(Text("After: ").foregroundStyle(Theme.muted))\(change.after)")
        }
        .font(.dm(15))
        .foregroundStyle(Theme.foreground)
    }

    private func outline(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.foreground)
            if lines.isEmpty {
                Text(ProposalPage.nothingPlannedText)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { line in
                Text("• \(line.element)")
                    .foregroundStyle(Theme.foreground)
            }
        }
        .font(.dm(15))
    }
}

private struct ProposalRemovalCard: View {
    let removal: ProposalPage.Removal

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(removal.title)
                    .font(.dm(17, .semibold))
                    .foregroundStyle(Theme.foreground)
                Text(removal.detail)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
            Text("\(Text(ProposalPage.coachReasonLabel).foregroundStyle(Theme.muted))\(removal.reason)")
                .font(.dm(15))
                .foregroundStyle(Theme.foreground)
            Text(ProposalPage.removeHint)
                .font(.dm(15))
                .foregroundStyle(Theme.foreground)
            CoachLink(title: ProposalPage.viewWorkoutLink, route: .workout(removal.id))
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What became of a decided proposal.
struct ProposalOutcome: View {
    let outcome: ProposalPage.Outcome

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlanReviewHeading(text: ProposalPage.outcomeTitle)
            status
                .font(.dm(15))
            if let note = outcome.note {
                Text("\(Text("Note: ").fontWeight(.semibold))\(note)")
                    .font(.dm(15))
                    .foregroundStyle(Theme.foreground)
            }
            if let revision = outcome.revision {
                Text(revision)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(outcome.workouts) { workout in
                CoachLink(title: workout.title, route: .workout(workout.id))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var status: Text {
        let word = Text(outcome.status).foregroundStyle(Theme.foreground)
        guard let time = outcome.time else { return word }
        return Text("\(word)\(Text(time).foregroundStyle(Theme.muted))")
    }
}
