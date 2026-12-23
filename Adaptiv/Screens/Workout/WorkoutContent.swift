import AdaptivKit
import SwiftUI

/// The page's content, in the web app's order for strength and for cardio. No lazy containers, so
/// that every part exists at large text sizes and for the tests.
struct WorkoutContent: View {
    let detail: WorkoutDetail
    let isBusy: Bool
    let isStarting: Bool
    let start: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(AppNavigator.self) var navigator
    @Environment(\.dynamicTypeSize) var typeSize
    @State var showsHistory = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch detail.plan {
            case .strength(let strength):
                strengthPage(strength)
            case .cardio(let cardio):
                cardioPage(cardio)
            }
            if let linked = detail.linked {
                linkedCard(linked)
            }
            recommendations
            if !detail.sessions.isEmpty {
                sessions
            }
            history
        }
    }

    // MARK: - Strength

    @ViewBuilder private func strengthPage(_ strength: WorkoutDetail.Strength) -> some View {
        VStack(spacing: 6) {
            title
            subtitle
            statusChip
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // At the top, so that it is reachable without scrolling.
        if detail.canStart {
            Button(action: start) {
                Text(isStarting ? "Starting…" : "Start workout")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.workoutStart)
        }
        resume
        stats(strength.stats)
        meta
        if let instructions = detail.instructions {
            card("Instructions") {
                Text(instructions)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        }
        if strength.exercises.isEmpty {
            card(nil) {
                Text("No exercises planned.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        }
        ForEach(strength.exercises) { exercise in
            ExercisePlanCard(exercise: exercise) { id in navigator.open(.exercise(id)) }
        }
        MusclesSection(summary: strength.muscles)
    }

    private func stats(_ stats: PlannedStrengthStats) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            stat("Exercises", value: String(stats.exercises))
            stat("Sets", value: String(stats.sets))
            stat("Volume", value: stats.volume, spoken: "Planned volume (calculated)")
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .card()
    }

    private func stat(_ label: String, value: String, spoken: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.foreground)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spoken ?? label): \(value == CardioPlan.missing ? "no data" : value)")
    }

    // MARK: - Cardio

    @ViewBuilder private func cardioPage(_ cardio: WorkoutDetail.Cardio) -> some View {
        let color = WorkoutStyle.color(detail.sport ?? "other")
        VStack(alignment: .leading, spacing: 10) {
            statusChip
                .frame(maxWidth: .infinity)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: WorkoutStyle.symbol(detail.type))
                    .font(.title)
                    .foregroundStyle(WorkoutStyle.color(detail.type))
                    .frame(minWidth: 42)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title
                    subtitle
                }
            }
        }
        resume
        cardioStats(cardio.stats)
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Structure", aside: "height = intensity · width = time")
            if cardio.chart.bars.isEmpty {
                Text("No steps planned, so there is nothing to draw.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            } else {
                StructureChartView(layout: cardio.chart, labels: cardio.labels, color: color)
            }
            Text(cardio.overlayNote)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        }
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader("Steps", aside: nil)
            PlanStepList(
                tree: cardio.tree, distanceUnit: cardio.distanceUnit, paceUnit: cardio.paceUnit, sport: detail.sport,
                color: color)
        }
        card("Workout Notes") {
            Text(detail.instructions ?? "No notes")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        meta
    }

    private func cardioStats(_ stats: [WorkoutDetail.Stat]) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            ForEach(stats, id: \.label) { stat in
                VStack(alignment: .leading, spacing: 2) {
                    Text(stat.note.map { "\(stat.label) · \($0)" } ?? stat.label)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.muted2)
                    Text(
                        "\(stat.value)\(Text(stat.unit.isEmpty ? "" : " \(stat.unit)").font(.footnote).foregroundStyle(Theme.muted))"
                    )
                    .font(.title2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    [stat.label, stat.note == nil ? "" : "estimated", stat.value, stat.unit].filter { !$0.isEmpty }
                        .joined(separator: ", "))
            }
        }
    }

    // MARK: - Header and meta

    private var title: some View {
        Text(detail.title)
            .font(.title2.weight(.heavy))
            .foregroundStyle(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
    }

    private var subtitle: some View {
        Text(detail.subtitle)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.muted)
    }

    private var statusChip: some View {
        Text(detail.statusLabel)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(WorkoutStyle.color(detail.type).opacity(0.18), in: Capsule())
            .accessibilityLabel("Status: \(detail.statusLabel)")
            .accessibilityIdentifier(AccessibilityID.workoutStatus)
    }

    @ViewBuilder private var resume: some View {
        if let sessionId = detail.activeSessionId {
            Button {
                navigator.open(.session(sessionId))
            } label: {
                Text("Resume logging")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentButtonStyle())
            .accessibilityIdentifier(AccessibilityID.workoutResume)
        }
    }

    @ViewBuilder private var meta: some View {
        VStack(spacing: 4) {
            Text(detail.revisionLine)
            if let template = detail.template {
                link("From: \(template.name)", identifier: AccessibilityID.workoutTemplate) {
                    navigator.open(.template(template.id))
                }
            }
            if let goal = detail.goal {
                link(
                    "Goal: \(goal.name)" + (detail.phase.map { " · Phase: \($0)" } ?? ""),
                    identifier: AccessibilityID.workoutGoal
                ) {
                    navigator.open(.goal(goal.id))
                }
            } else if let phase = detail.phase {
                Text("Phase: \(phase)")
            }
        }
        .font(.footnote)
        .foregroundStyle(Theme.muted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        if let reason = detail.reason {
            card(nil) {
                Text("Reason: \(reason)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
                if let replacing = detail.replacingWorkoutId {
                    link("View the replacing workout", identifier: AccessibilityID.workoutReplacing) {
                        navigator.open(.workout(replacing))
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private func link(_ text: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .underline()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Cards

    private func linkedCard(_ linked: WorkoutDetail.Linked) -> some View {
        Button {
            navigator.open(.activity(linked.activityId))
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("GARMIN ACTIVITY · \(linked.badge)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.muted)
                Text(linked.sport)
                    .font(.headline)
                    .foregroundStyle(Theme.foreground)
                if !linked.line.isEmpty {
                    Text(linked.line)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            ["Garmin activity", linked.badge, linked.sport, linked.line].filter { !$0.isEmpty }
                .joined(separator: ", ")
        )
        .accessibilityIdentifier(AccessibilityID.workoutLinked)
    }

    private var recommendations: some View {
        card("Coach recommendations") {
            if detail.notes.isEmpty {
                Text("No recommendations for this workout yet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(detail.notes) { note in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(WorkoutStyle.noteColor(note.severity))
                            .frame(width: 10, height: 10)
                            .accessibilityHidden(true)
                        Text([note.severityLabel, note.date].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                    }
                    Text(note.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.foreground)
                    Text(note.body)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var sessions: some View {
        card("Sessions") {
            ForEach(detail.sessions) { session in
                Button {
                    navigator.open(.session(session.id))
                } label: {
                    HStack(spacing: 8) {
                        Text(session.date)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(session.status)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                        Image(systemName: "chevron.forward")
                            .font(.footnote)
                            .foregroundStyle(Theme.structureText)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Session \(session.date), \(session.status)")
                .accessibilityIdentifier(AccessibilityID.workoutSession(session.id.uuidString.lowercased()))
            }
        }
    }

    /// Collapsed, as in the web app.
    private var history: some View {
        card(nil) {
            Button {
                showsHistory.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(detail.historyTitle)
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: showsHistory ? "chevron.up" : "chevron.down")
                        .foregroundStyle(Theme.structureText)
                }
                .multilineTextAlignment(.leading)
                .foregroundStyle(Theme.foreground)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsHistory ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(AccessibilityID.workoutHistory)
            if showsHistory {
                if detail.history.isEmpty {
                    Text("No changes since creation.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                } else {
                    ForEach(detail.history, id: \.self) { line in
                        Text(line)
                            .font(.subheadline)
                            .foregroundStyle(Theme.foreground)
                    }
                    Text("Times shown in \(detail.timezone).")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func sectionHeader(_ title: String, aside: String?) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        return layout {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if let aside {
                Text(aside)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.muted2)
            }
        }
    }

    private func card<Content: View>(_ title: String?, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
            }
            content()
        }
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
