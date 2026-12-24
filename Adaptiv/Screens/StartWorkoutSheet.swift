import AdaptivKit
import Observation
import SwiftUI

/// What the sheet was asked with: today's planned workouts, as they were when it was opened.
struct StartRequest: Identifiable {
    let id = UUID()
    let replaceable: [StartRules.Replaceable]
}

/// Set by the builder inside the sheet: the session to open once the sheet is gone.
@MainActor
@Observable
final class StartFlow {
    var sessionId: UUID?
}

/// "Start workout", which is off while a workout is running, with the way to that one.
struct StartWorkoutButton: View {
    let running: UUID?
    let start: () -> Void
    let open: (UUID) -> Void

    var body: some View {
        VStack(spacing: 4) {
            Button(action: start) {
                Label("Start workout", systemImage: "play.fill")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(running != nil)
            .opacity(running != nil ? 0.5 : 1)
            .accessibilityLabel(
                running == nil ? "Start workout" : "Start workout (finish or discard your current workout first)"
            )
            .accessibilityIdentifier(AccessibilityID.startWorkout)
            if let running {
                Text(StartRules.blockedMessage)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Button("Go to the running workout") { open(running) }
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.startRunning)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The web app's start sheet: a type, then its builder, which starts the workout at once.
struct StartWorkoutSheet: View {
    let replaceable: [StartRules.Replaceable]
    /// The workout runs; the sheet closes itself.
    let started: (UUID) -> Void

    @Environment(\.dismiss) var dismiss
    @State var path: [PlanType] = []
    @State var flow = StartFlow()

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        Text("Start workout").font(.dm(28, .bold)).foregroundStyle(Theme.foreground)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        CircleButton(icon: .close, label: "Close", identifier: AccessibilityID.startClose) { dismiss() }
                    }
                    TypeChoice { path.append($0) }
                }
                .padding(22)
            }
            .screenBackground()
            .ownTop()
            .navigationDestination(for: PlanType.self) { builder($0) }
        }
        .environment(flow)
        .tint(Theme.structureText)
        .onChange(of: flow.sessionId) { _, id in
            guard let id else { return }
            started(id)
            dismiss()
        }
    }

    @ViewBuilder private func builder(_ type: PlanType) -> some View {
        if let sport = Sport(rawValue: type.rawValue) {
            CardioBuilderScreen(model: .cardio(sport, .adhoc(replaceable)))
        } else {
            StrengthBuilderScreen(target: .adhoc(replaceable))
        }
    }
}
