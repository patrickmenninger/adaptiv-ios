import AdaptivKit
import SwiftUI

/// Today's workouts, all of them.
struct TodaySection: View {
    let summary: TodaySummary
    let title: String
    /// The workout in progress, which blocks a start.
    let running: UUID?
    let start: () -> Void
    @Environment(AppNavigator.self) var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading(title: title) {
                if let note = summary.generalNote {
                    noteButton(note)
                }
            }
            Button {
                navigator.open(.calendar)
            } label: {
                Text(summary.countText)
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.muted)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the calendar")
            if summary.rows.isEmpty {
                empty
            } else {
                rows
            }
            StartWorkoutButton(running: running, start: start, open: { navigator.open(.session($0)) })
                .padding(.top, 8)
        }
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(summary.rows) { row in
                TodayRow(row: row)
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 4) {
            Text("No workouts planned today")
                .fontWeight(.medium)
                .foregroundStyle(Theme.foreground)
            Button("Plan a workout") { navigator.open(.newWorkout(nil)) }
                .font(.app(.subheadline))
                .underline()
                .foregroundStyle(Theme.structureText)
                .frame(minHeight: 44)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private func noteButton(_ note: TodaySummary.GeneralNote) -> some View {
        Button {
            navigator.open(.coach)
        } label: {
            Image(systemName: "note.text")
                .foregroundStyle(Theme.muted)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(WorkoutStyle.noteColor(note.severity))
                        .frame(width: 10, height: 10)
                        .padding(8)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(note.label)
    }
}
