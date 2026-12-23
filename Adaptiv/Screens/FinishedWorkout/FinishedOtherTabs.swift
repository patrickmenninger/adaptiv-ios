import AdaptivKit
import SwiftUI

/// The linked Garmin activity: the web app's `GarminSection`, without the linking.
struct FinishedGarminTab: View {
    let garmin: FinishedWorkout.Garmin?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let garmin {
                linked(garmin)
            } else {
                unlinked
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func linked(_ garmin: FinishedWorkout.Garmin) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { title(garmin) }
                VStack(alignment: .leading, spacing: 8) { title(garmin) }
            }
            muted(garmin.summary)
            RowDivider()
            Text("Source-provided by Garmin; values marked calculated are worked out by this app.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            if garmin.isSuggested {
                NoticeView(tone: .info, text: "Suggested match — confirm it on the activity page.")
            }
            NavigationLink(value: AppRoute.activity(garmin.activityId)) {
                Text("Open Garmin activity")
                    .font(.subheadline.weight(.medium))
                    .underline()
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.finishedActivity)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        GarminDetailsView(content: garmin.content) { EmptyView() }
    }

    @ViewBuilder private func title(_ garmin: FinishedWorkout.Garmin) -> some View {
        Text("Garmin data")
            .font(.headline)
            .foregroundStyle(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
        ChipView(garmin.status, foreground: Theme.muted, background: Theme.cell)
    }

    private var unlinked: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No Garmin activity linked")
                .font(.headline)
                .foregroundStyle(Theme.foreground)
            muted(
                "When Garmin syncs an activity that matches this workout, its data shows here. You can also link one from its activity page."
            )
            NavigationLink(value: AppRoute.activities) {
                Text("Garmin activities")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier(AccessibilityID.finishedActivities)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
    }
}

/// The volume of a strength workout, or the actual values of a cardio one: the web app's Insights tab.
struct FinishedInsightsTab: View {
    let content: FinishedWorkout.Content
    // Not private, or the memberwise initializer would be.
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var setsWidth: CGFloat = 36
    @ScaledMetric var repsWidth: CGFloat = 40
    @ScaledMetric var volumeWidth: CGFloat = 76

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "Volume") { EmptyView() }
            VStack(alignment: .leading, spacing: 8) {
                switch content {
                case .strength(let strength):
                    volume(strength)
                case .cardio(let cardio):
                    ForEach(cardio.insights) { field in
                        FinishedFieldRow(field: field)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            switch content {
            case .strength(let strength):
                MusclesSection(summary: strength.muscles, title: "Muscles worked", linksToExercises: true)
            case .cardio:
                Text("Muscles worked are shown for strength workouts.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            }
        }
    }

    @ViewBuilder private func volume(_ strength: FinishedStrength) -> some View {
        if let empty = strength.volumeEmptyText {
            Text(empty)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        } else {
            Text("Calculated from logged sets: reps × weight.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            VStack(spacing: 0) {
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: 8) {
                        Text("Exercise").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Sets").frame(width: setsWidth, alignment: .trailing)
                        Text("Reps").frame(width: repsWidth, alignment: .trailing)
                        Text("Volume").frame(width: volumeWidth, alignment: .trailing)
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
                }
                ForEach(strength.volume) { row in
                    RowDivider()
                    line(row.name, row.figures, isTotal: false)
                }
                RowDivider()
                line("Total", strength.volumeTotal, isTotal: true)
            }
        }
    }

    private func line(_ name: String, _ figures: VolumeFigures, isTotal: Bool) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                    Text("Sets \(figures.sets) · Reps \(figures.reps) · Volume \(figures.volume)")
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 8) {
                    Text(name).frame(maxWidth: .infinity, alignment: .leading)
                    Text(String(figures.sets)).frame(width: setsWidth, alignment: .trailing)
                    Text(String(figures.reps)).frame(width: repsWidth, alignment: .trailing)
                    Text(figures.volume)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(width: volumeWidth, alignment: .trailing)
                }
            }
        }
        .font(.subheadline.weight(isTotal ? .semibold : .regular).monospacedDigit())
        .foregroundStyle(Theme.foreground)
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(figures.sets) sets, \(figures.reps) reps, volume \(figures.volume)")
    }
}

/// How the session felt, read-only: only what was entered.
struct FinishedNotesTab: View {
    let workout: FinishedWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading(title: "Workout notes") { EmptyView() }
            VStack(alignment: .leading, spacing: 12) {
                if workout.notes.isEmpty && workout.generalNotes == nil {
                    Text(FinishedWorkout.noNotesText)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                ForEach(workout.notes) { field in
                    FinishedFieldRow(field: field)
                }
                if let text = workout.generalNotes {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("General Notes")
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                        Text(text)
                            .font(.subheadline)
                            .foregroundStyle(Theme.foreground)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
