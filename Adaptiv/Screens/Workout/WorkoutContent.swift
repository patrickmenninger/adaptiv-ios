import AdaptivKit
import SwiftUI

/// A planned workout: what to do, and under it what belongs to it.
struct WorkoutContent: View {
    let detail: WorkoutDetail
    @Environment(AppNavigator.self) private var navigator

    init(detail: WorkoutDetail) {
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageTitle(
                icon: WorkoutStyle.icon(detail.type), color: WorkoutStyle.color(detail.type), title: detail.title,
                subtitle: detail.when)
            .padding(.top, 14)
            if let state = detail.stateLine {
                Text(state)
                    .font(.dm(15, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .padding(.top, 10)
                    .accessibilityIdentifier(AccessibilityID.workoutStatus)
            }
            if let reason = detail.reason {
                Text(reason).font(.dm(15)).foregroundStyle(Theme.muted).padding(.top, 4)
            }
            if let replacing = detail.replacingWorkoutId {
                link("See the workout that replaced it", identifier: AccessibilityID.workoutReplacing) {
                    navigator.open(.workout(replacing))
                }
            }
            PlanBody(
                plan: detail.plan, type: detail.type, instructions: detail.instructions,
                last: detail.last, openExercise: { navigator.open(.exercise($0)) })
            coach
            linked
            sessions
            belongings
        }
    }

    // MARK: - What belongs to it

    @ViewBuilder private var coach: some View {
        if !detail.notes.isEmpty {
            part("From your coach")
            ForEach(detail.notes) { note in
                VStack(alignment: .leading, spacing: 3) {
                    Text(note.title).font(.dm(16, .semibold)).foregroundStyle(Theme.foreground)
                    Text(note.body).font(.dm(15)).foregroundStyle(Theme.muted)
                    if let date = note.date { Text(date).font(.dm(13)).foregroundStyle(Theme.muted) }
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private var linked: some View {
        if let linked = detail.linked {
            part("Garmin")
            row(
                linked.sport, linked.line, linked.badge == "Confirmed" ? nil : linked.badge,
                identifier: AccessibilityID.workoutLinked
            ) { navigator.open(.activity(linked.activityId)) }
        }
    }

    @ViewBuilder private var sessions: some View {
        if !detail.sessions.isEmpty {
            part("Done")
            ForEach(detail.sessions) { session in
                row(
                    session.date, "", session.status,
                    identifier: AccessibilityID.workoutSession(session.id.uuidString.lowercased())
                ) { navigator.open(.session(session.id)) }
            }
        }
    }

    @ViewBuilder private var belongings: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let goal = detail.goal {
                link(
                    "For \(goal.name)" + (detail.phase.map { ", \($0) phase" } ?? ""),
                    identifier: AccessibilityID.workoutGoal
                ) { navigator.open(.goal(goal.id)) }
            }
            if let template = detail.template {
                link("From \(template.name)", identifier: AccessibilityID.workoutTemplate) {
                    navigator.open(.template(template.id))
                }
            }
        }
        .padding(.top, 12)
    }

    private func part(_ title: String) -> some View {
        SectionTitle(title: title).padding(.top, 24).padding(.bottom, 2)
    }

    private func row(
        _ title: String, _ line: String, _ aside: String?, identifier: String, open: @escaping () -> Void
    ) -> some View {
        Button(action: open) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.dm(16, .medium)).foregroundStyle(Theme.foreground)
                    if !line.isEmpty { Text(line).font(.dm(14)).foregroundStyle(Theme.muted) }
                }
                Spacer(minLength: 8)
                if let aside { Text(aside).font(.dm(14)).foregroundStyle(Theme.muted) }
                Icon.chevronRight.view(18).foregroundStyle(Theme.structureText)
            }
            .frame(minHeight: 50)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func link(_ text: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.dm(15, .medium))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
            .accessibilityIdentifier(identifier)
    }
}

/// The plan itself, for a planned and for a general workout: numbers, shape, exercises or steps, notes.
struct PlanBody: View {
    let plan: WorkoutDetail.Plan
    let type: String
    let instructions: String?
    var last: [UUID: String] = [:]
    var openExercise: ((UUID) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch plan {
            case .strength(let strength):
                HStack(alignment: .top) {
                    Stat(
                        value: "\(strength.stats.exercises)",
                        label: strength.stats.exercises == 1 ? "exercise" : "exercises")
                    Spacer()
                    Stat(value: "\(strength.stats.sets)", label: strength.stats.sets == 1 ? "set" : "sets")
                    Spacer()
                    if let time = strength.plannedTime {
                        Stat(value: time, label: "planned time")
                    } else {
                        Stat(value: strength.stats.volume, label: "volume")
                    }
                }
                .padding(.trailing, 26)
                .padding(.vertical, 20)
                ExerciseLines(exercises: strength.exercises, last: last, open: openExercise)
            case .cardio(let cardio):
                HStack(alignment: .top, spacing: 44) {
                    if let time = cardio.plannedTime { Stat(value: time, label: "planned time") }
                    ShapeStat(shape: cardio.shape, sport: Sport(rawValue: type) ?? .other, unit: cardio.distanceUnit)
                }
                .padding(.top, 20)
                .padding(.bottom, 16)
                if !cardio.shape.bars.isEmpty {
                    ShapeWithTimes(shape: cardio.shape, color: WorkoutStyle.color(type), end: cardio.end)
                        .padding(.bottom, 14)
                }
                StepLines(items: cardio.items, color: WorkoutStyle.color(type))
            }
            if let instructions {
                Text(instructions)
                    .font(.dm(16))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Hairline() }
            } else {
                Hairline()
            }
        }
    }
}
