import AdaptivKit
import SwiftUI

/// What is on the card: today's workouts, the week and the way to the goal.
struct HomeContent: View {
    let view: HomeViewData
    let isFromAnotherDay: Bool
    let error: UserFacingError?
    let retry: () -> Void
    let showGoal: () -> Void
    @Environment(AppNavigator.self) private var navigator
    @Environment(CoachModel.self) private var coach
    @Environment(\.homeDrag) private var drag

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let error {
                savedNotice(error)
            }
            today
            // The week and the goal keep to the bottom of the card, however few workouts there are.
            Spacer(minLength: 0)
            Hairline()
            WeekSection(summary: WeekSummary(view)) { open(.history) }
                .padding(.top, 20)
            goal
        }
    }

    private func open(_ route: AppRoute) { tap { navigator.open(route) } }

    private func tap(_ action: () -> Void) {
        if let drag { drag.tap(action) } else { action() }
    }

    @ViewBuilder private var today: some View {
        let rows = TodaySummary(view).rows
        if rows.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text("No workouts planned today").font(.dm(17, .medium)).foregroundStyle(Theme.foreground)
                Button("Plan a workout") { open(.newWorkout(nil)) }
                    .font(.dm(15, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
            }
            .padding(.vertical, 12)
        } else {
            ForEach(rows) { row in
                if row.id != rows.first?.id { Hairline() }
                Button {
                    open(row.sessionId.map(AppRoute.session) ?? .workout(row.id))
                } label: {
                    WorkoutRow(row: row)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.todayRow(row.id.uuidString.lowercased()))
                if let change = coach.pendingChange(for: row.id) {
                    suggestion(change)
                }
            }
        }
    }

    /// The change the coach suggests for a workout, under it.
    private func suggestion(_ change: CoachViewData.ProposalRow) -> some View {
        Button {
            open(.coachProposal(change.id))
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your coach suggests a change").font(.dm(15, .semibold)).foregroundStyle(Theme.structureText)
                Text(change.rationale).font(.dm(13)).foregroundStyle(Theme.muted).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 94)
        .padding(.bottom, 14)
    }

    @ViewBuilder private var goal: some View {
        Button {
            if view.goal == nil { open(.newGoal) } else { tap(showGoal) }
        } label: {
            VStack(spacing: 1) {
                SwipeUpHint()
                Text(goalText).font(.dm(15, .medium))
            }
            .foregroundStyle(Theme.structureText)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
        .accessibilityHint(view.goal == nil ? "" : "Also opens with a swipe up")
        .accessibilityIdentifier(AccessibilityID.homeGoal)
    }

    private var goalText: String {
        guard let goal = view.goal else { return "Set a goal" }
        let summary = GoalSummary(goal, today: view.today)
        guard let days = summary.days, (goal.progress.daysToTarget ?? 0) >= 0 else { return summary.name }
        return "\(summary.name), \(days) \(days == "1" ? "day" : "days")"
    }

    private func savedNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(
                tone: .warning,
                text: isFromAnotherDay
                    ? "Showing saved data from \(DateText.formatCalendarDate(view.today.description, style: .weekday)). \(error.message)"
                    : "Showing saved data. \(error.message)")
            if error.isRetryable {
                Button("Try again", action: retry)
                    .font(.dm(15, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }
}

/// An arrow that nudges upwards when Home appears: the goal is one swipe up.
private struct SwipeUpHint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudges = 0

    var body: some View {
        Icon.chevronUp.view(20)
            .phaseAnimator([0, -6, 0, -6], trigger: nudges) { arrow, lift in
                arrow.offset(y: lift)
            } animation: { _ in
                .easeInOut(duration: 0.4)
            }
            .onAppear { if !reduceMotion { nudges += 1 } }
            .accessibilityHidden(true)
    }
}

/// "This week": workouts done against planned, per sport.
struct WeekSection: View {
    let summary: WeekSummary
    /// To the history.
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "This week", detail: "done / planned")
            // Not a lazy grid: its rows would be missing for VoiceOver until they are scrolled near.
            Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 20) {
                ForEach(Array(stride(from: 0, to: summary.rows.count, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(summary.rows[start..<min(start + columns, summary.rows.count)]) { row in
                            Button(action: open) { sport(row) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(row.accessibilityLabel)
                        }
                    }
                }
            }
        }
    }

    private var columns: Int { typeSize.isAccessibilitySize ? 1 : 2 }

    private func sport(_ row: WeekSummary.Row) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(WorkoutStyle.color(row.id)).frame(width: 7, height: 7)
                Text(row.label).font(.dm(15, .semibold))
                Spacer(minLength: 4)
                Text("\(row.done)\(Text(" / \(row.planned)").font(.dm(15)).foregroundStyle(Theme.muted))")
                    .font(.dm(15, .semibold))
            }
            .foregroundStyle(Theme.foreground)
            ProgressBar(
                fraction: row.planned == 0 ? (row.done > 0 ? 1 : 0) : Double(row.done) / Double(row.planned),
                color: WorkoutStyle.color(row.id))
        }
        .contentShape(Rectangle())
    }
}

struct ProgressBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        Capsule()
            .fill(Theme.soft2)
            .frame(height: 5)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
    }
}
