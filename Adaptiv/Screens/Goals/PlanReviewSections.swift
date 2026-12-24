import AdaptivKit
import SwiftUI

struct PlanReviewHeading: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.app(.headline))
            .foregroundStyle(Theme.foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Why this plan, its overview and its phases.
struct PlanReviewIntro: View {
    let page: PlanReviewPage

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PlanReviewHeading(text: "Why this plan")
            Text(page.rationale)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
            if let overview = page.overview {
                PlanReviewHeading(text: "Overview")
                PlanOverviewView(overview: overview)
            }
            PlanReviewHeading(text: "Phases")
            phases
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var phases: some View {
        if page.phases.isEmpty {
            Text(PlanReviewPage.noPhasesText)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        } else {
            bar
            ForEach(Array(page.phases.enumerated()), id: \.offset) { phase in
                card(phase.element)
            }
        }
    }

    /// Each phase's share of the plan's days.
    private var bar: some View {
        let total = max(1, page.phases.reduce(0) { $0 + max(0, $1.days) })
        return GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(Array(page.phases.enumerated()), id: \.offset) { phase in
                    Rectangle()
                        .fill(Theme.structureText.opacity(phase.offset % 2 == 0 ? 1 : 0.45))
                        .frame(width: proxy.size.width * CGFloat(max(0, phase.element.days)) / CGFloat(total))
                }
            }
        }
        .frame(height: 8)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }

    private func card(_ phase: PlanReviewPage.PhaseCard) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(phase.title)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            Text(phase.dates)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            if let focus = phase.focus {
                Text(focus)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}

struct PlanReviewSuperseded: View {
    let superseded: PlanReviewPage.Superseded

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlanReviewHeading(text: "Replaces earlier phases")
            Text(superseded.intro)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            ForEach(Array(superseded.lines.enumerated()), id: \.offset) { line in
                Text("• \(line.element)")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The proposed milestones: with a choice and a date each, or as a list where nothing can be decided.
struct PlanReviewMilestones: View {
    let page: PlanReviewPage
    /// The days a milestone may be moved within; nil where no decision is offered.
    let bounds: PlanReviewViewData.DateBounds?
    @Binding var choices: PlanReviewChoices

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlanReviewHeading(text: "Proposed milestones")
            if page.milestones.isEmpty {
                muted(PlanReviewPage.noMilestonesText)
            } else if page.offersDecisions {
                muted(PlanReviewPage.milestoneHint)
                ForEach(page.milestones) { milestone in
                    card(milestone)
                }
            } else {
                ForEach(page.milestones) { milestone in
                    Text(milestone.line)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.foreground)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
    }

    private func card(_ milestone: PlanReviewPage.Milestone) -> some View {
        let isKept = !choices.removed.contains(milestone.id)
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: keep(milestone.id)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(milestone.name)
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(isKept ? Theme.foreground : Theme.muted)
                        .strikethrough(!isKept)
                    Text("\(milestone.kind) · \(isKept ? "Keep" : "Removed")")
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                }
            }
            .tint(Theme.structure)
            .frame(minHeight: 44)
            .accessibilityIdentifier(AccessibilityID.planMilestone(milestone.id))
            DatePicker("Date", selection: date(milestone), in: range(milestone), displayedComponents: .date)
                .font(.app(.subheadline))
                .pickerCalendar()
                .disabled(!isKept)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func keep(_ index: Int) -> Binding<Bool> {
        Binding(
            get: { !choices.removed.contains(index) },
            set: { isOn in
                if isOn { choices.removed.remove(index) } else { choices.removed.insert(index) }
            })
    }

    private func date(_ milestone: PlanReviewPage.Milestone) -> Binding<Date> {
        Binding(
            get: { PickerValues.date(choices.dates[milestone.id] ?? milestone.date) },
            set: {
                guard let day = PickerValues.calendarDate($0) else { return }
                choices.dates[milestone.id] = day == milestone.date ? nil : day
            })
    }

    /// The server's bounds, widened to hold the chosen day: a picker must not show another day than
    /// the one that would be sent. "Accept plan" says when it is out of bounds.
    private func range(_ milestone: PlanReviewPage.Milestone) -> ClosedRange<Date> {
        let chosen = choices.dates[milestone.id] ?? milestone.date
        let first = min(bounds?.min ?? chosen, chosen)
        let last = max(bounds?.max ?? chosen, chosen)
        return PickerValues.date(first)...PickerValues.date(last)
    }
}

/// Planned workouts on the plan's days: keep both, or let the coach's workout replace one.
struct PlanReviewConflicts: View {
    let conflicts: [PlanReviewPage.Conflict]
    @Binding var choices: PlanReviewChoices

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlanReviewHeading(text: "Already on your calendar")
            Text(PlanReviewPage.conflictHint)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            ForEach(conflicts) { conflict in
                card(conflict)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func card(_ conflict: PlanReviewPage.Conflict) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(conflict.title)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            Text(conflict.detail)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            option(PlanReviewPage.keepBothLabel, conflict: conflict.id, replaces: false)
            option(PlanReviewPage.replaceLabel, conflict: conflict.id, replaces: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func option(_ label: String, conflict: UUID, replaces: Bool) -> some View {
        let isChosen = choices.replaced.contains(conflict) == replaces
        return Button {
            if replaces { choices.replaced.insert(conflict) } else { choices.replaced.remove(conflict) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isChosen ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(Theme.structureText)
                    .accessibilityHidden(true)
                Text(label)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(
            AccessibilityID.planConflict(conflict.uuidString.lowercased(), replace: replaces))
    }
}
