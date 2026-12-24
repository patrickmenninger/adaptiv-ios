import AdaptivKit
import SwiftUI

/// A planned exercise: its name (a link to its page), tags, note, rest and planned sets.
struct ExercisePlanCard: View {
    let exercise: WorkoutDetail.Exercise
    let openExercise: (UUID) -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var numberWidth: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            name
            if !exercise.tags.isEmpty {
                tags
            }
            if let instructions = exercise.instructions {
                Text(instructions)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            if let rest = exercise.rest {
                Text(rest)
                    .font(.app(.subheadline).monospacedDigit())
                    .foregroundStyle(Theme.muted)
            }
            sets
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.workoutExercise(exercise.id.uuidString.lowercased()))
    }

    @ViewBuilder private var name: some View {
        let label = HStack(spacing: 10) {
            Image(systemName: "dumbbell")
                .foregroundStyle(Theme.cLift)
                .accessibilityHidden(true)
            Text(exercise.name)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            if exercise.exerciseId != nil {
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(minHeight: 44)
        if let id = exercise.exerciseId {
            Button {
                openExercise(id)
            } label: {
                label.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(exercise.name)
            .accessibilityHint("Opens the exercise")
        } else {
            label
        }
    }

    private var tags: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        return layout {
            ForEach(exercise.tags, id: \.self) { tag in
                Text(tag)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 2)
                    .background(Theme.cell, in: Capsule())
            }
        }
    }

    @ViewBuilder private var sets: some View {
        if exercise.sets.isEmpty {
            Text("No sets.")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                row("Set", "Planned")
                    .font(.app(.caption))
                    .accessibilityHidden(true)
                ForEach(Array(exercise.sets.enumerated()), id: \.offset) { index, text in
                    row("\(index + 1)", text)
                        .font(.app(.subheadline).monospacedDigit())
                        .overlay(alignment: .top) {
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Set \(index + 1), \(text)")
                }
            }
        }
    }

    private func row(_ number: String, _ planned: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(number)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.foreground)
                .frame(width: numberWidth, alignment: .leading)
            Text(planned)
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
    }
}
