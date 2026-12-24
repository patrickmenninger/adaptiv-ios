import AdaptivKit
import SwiftUI

/// Proposed workouts by week. Its parts are rows of the stack around it, which has no spacing. A closed
/// week builds only its header, which keeps a long plan light without a lazy stack.
struct PlanWeekList: View {
    let weeks: [PlanWeek]
    /// The weeks that are open, by their first day.
    @Binding var expanded: Set<CalendarDate>

    var body: some View {
        ForEach(weeks) { week in
            PlanWeekHeader(week: week, isOpen: expanded.contains(week.id)) {
                if expanded.remove(week.id) == nil { expanded.insert(week.id) }
            }
            if expanded.contains(week.id) {
                ForEach(week.workouts) { workout in
                    PlanWorkoutView(workout: workout)
                }
            }
        }
    }
}

private struct PlanWeekHeader: View {
    let week: PlanWeek
    let isOpen: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(week.title)
                        .font(.dm(16, .semibold))
                        .foregroundStyle(Theme.foreground)
                    Text(week.countText)
                        .font(.dm(14))
                        .foregroundStyle(Theme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                (isOpen ? Icon.chevronUp : Icon.chevronDown).view(16)
                    .foregroundStyle(Theme.structureText)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityIdentifier(AccessibilityID.planWeek(week.id.description))
    }
}

/// One proposed workout: what and when, then its exercises or steps.
private struct PlanWorkoutView: View {
    let workout: PlanWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading
            if let instructions = workout.instructions {
                Text(instructions)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 18)
        .padding(.bottom, 6)
    }

    private var heading: some View {
        HStack(spacing: 14) {
            WorkoutStyle.icon(workout.type).view(30).foregroundStyle(WorkoutStyle.color(workout.type))
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title)
                    .font(.dm(18, .bold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                Text(workout.date)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
                Text(workout.meta)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch workout.content {
        case .strength(let exercises):
            if exercises.isEmpty {
                Text("No exercises planned.")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            } else {
                // A proposed exercise has no page to open.
                VStack(spacing: 0) { ExerciseLines(exercises: exercises) }
            }
        case .cardio(let rows):
            PlanIntervalList(rows: rows, type: workout.type)
        }
    }
}

private struct PlanIntervalList: View {
    let rows: [PlanIntervalRow]
    let type: String

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if rows.isEmpty {
                Text("No steps planned.")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(rows) { item in
                row(item)
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) { Hairline() }
                    .accessibilityElement(children: .combine)
            }
        }
    }

    private func row(_ item: PlanIntervalRow) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle()
                .strokeBorder(WorkoutStyle.color(type), lineWidth: 2)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text([item.name, item.movement, item.round].compactMap { $0 }.joined(separator: " · "))
                        .font(.dm(16, .semibold))
                        .foregroundStyle(Theme.foreground)
                    if let targets = item.targets {
                        note(targets)
                    }
                    if let notes = item.notes {
                        note(notes)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !item.amount.isEmpty {
                    Text(item.amount)
                        .font(.dm(15).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
    }
}
