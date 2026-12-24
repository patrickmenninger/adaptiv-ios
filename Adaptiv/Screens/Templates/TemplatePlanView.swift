import AdaptivKit
import SwiftUI

/// What a general workout holds. No lazy containers, so that every part exists.
struct TemplatePlanView: View {
    private struct Stat: Identifiable {
        let label: String
        let value: String
        var id: String { label }
    }

    let detail: TemplateDetail
    @Environment(AppNavigator.self) var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch detail.plan {
            case .strength(let strength):
                strengthPlan(strength)
            case .cardio(let cardio, let totals):
                cardioPlan(cardio, totals)
            }
        }
    }

    @ViewBuilder private func strengthPlan(_ strength: WorkoutDetail.Strength) -> some View {
        stats([
            Stat(label: "Exercises", value: String(strength.stats.exercises)),
            Stat(label: "Sets", value: String(strength.stats.sets)),
            Stat(label: "Planned volume (calculated)", value: strength.stats.volume),
        ])
        instructions("Instructions")
        if strength.exercises.isEmpty {
            EmptyCard(title: "No exercises in this workout.")
        }
        ForEach(strength.exercises) { exercise in
            ExercisePlanCard(exercise: exercise) { id in navigator.open(.exercise(id)) }
        }
        MusclesSection(summary: strength.muscles)
    }

    @ViewBuilder private func cardioPlan(_ cardio: WorkoutDetail.Cardio, _ totals: PlannedCardioTotals) -> some View {
        stats([
            Stat(label: "Total duration", value: totals.duration),
            Stat(label: "Total distance", value: totals.distance),
            Stat(label: "Total steps", value: String(totals.steps)),
        ])
        PlanStepList(
            tree: cardio.tree, distanceUnit: cardio.distanceUnit, paceUnit: cardio.paceUnit, sport: detail.sport,
            color: WorkoutStyle.color(detail.type))
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        instructions("Plan notes")
    }

    private func stats(_ values: [Stat]) -> some View {
        VStack(spacing: 8) {
            ForEach(values) { stat in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(stat.label)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(stat.value)
                        .font(.app(.headline).monospacedDigit())
                        .foregroundStyle(Theme.foreground)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(stat.label), \(stat.value == CardioPlan.missing ? "no data" : stat.value)")
            }
        }
        .padding(16)
        .card()
    }

    @ViewBuilder private func instructions(_ title: String) -> some View {
        if let text = detail.instructions {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                Text(text)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
