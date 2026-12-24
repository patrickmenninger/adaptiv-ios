#if DEBUG
import AdaptivKit
import SwiftUI

/// The Live Activity's views with sample content, for screenshots: an activity itself cannot be
/// captured by a UI test. Debug builds, in UI-test mode only.
struct ActivityGallery: View {
    private static let session = UUID()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                lockScreen("Resting", "resting", content: Self.resting, isStale: false)
                lockScreen("Rest over", "over", content: Self.resting, isStale: true)
                lockScreen("Not resting", "working", content: Self.working, isStale: false)
                island(Self.resting, "island")
                lockScreen("Cannot be logged", "unloggable", content: Self.unloggable, isStale: false)
                island(Self.working, "islandWorking")
                compact
                cardio
            }
            .padding(16)
        }
        .screenBackground()
    }

    private static var resting: WorkoutActivityContent {
        WorkoutActivityContent(
            title: "Full Body Strength", clockStart: Date().addingTimeInterval(-754),
            resting: WorkoutActivityContent.Resting(
                endsAt: Date().addingTimeInterval(150), total: 180, label: "Back Squat", timerKey: "sample"),
            next: "Back Squat · Set 3 of 3", current: sample("Back Squat", 3, of: 3, "100 kg × 5 · RPE 8"))
    }

    private static var working: WorkoutActivityContent {
        WorkoutActivityContent(
            title: "Full Body Strength", clockStart: Date().addingTimeInterval(-754),
            next: "Barbell Row · Set 1 of 2", current: sample("Barbell Row", 1, of: 2, "BW × 10"))
    }

    private static var unloggable: WorkoutActivityContent {
        var content = working
        content.next = "Barbell Row · Set 2 of 2"
        content.current = sample("Barbell Row", 2, of: 2, "Target: @ 60 kg", canLog: false)
        return content
    }

    /// Paused, so that the time over an hour reads the same in every screenshot.
    private static var long: WorkoutActivityContent {
        var content = working
        content.pausedSeconds = 3761
        return content
    }

    private static func sample(
        _ exercise: String, _ number: Int, of count: Int, _ values: String, canLog: Bool = true
    ) -> WorkoutActivityContent.CurrentSet {
        WorkoutActivityContent.CurrentSet(
            exercise: exercise, number: number, count: count, values: values, canLog: canLog, blockId: UUID(),
            rowKey: UUID())
    }

    @ViewBuilder private var cardio: some View {
        lockScreen("Timed step", "stepTimed", content: Self.timedStep, isStale: false)
        lockScreen("Step done", "stepDone", content: Self.timedStep, isStale: true)
        lockScreen("Step without a duration", "stepUntimed", content: Self.untimedStep, isStale: false)
        lockScreen("Last step, paused", "stepLast", content: Self.lastStep, isStale: false)
        lockScreen("Step not started", "stepWaiting", content: Self.waitingStep, isStale: false)
        island(Self.timedStep, "islandStep")
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array([Self.timedStep, Self.untimedStep].enumerated()), id: \.offset) { _, content in
                compactRow(content)
            }
        }
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.gallerySample("compactStep"))
    }

    private static func running(_ step: WorkoutActivityContent.Step, paused: Int? = nil) -> WorkoutActivityContent {
        WorkoutActivityContent(
            title: "Easy Run", clockStart: Date().addingTimeInterval(-754), pausedSeconds: paused, sport: "run",
            step: step)
    }

    private static var timedStep: WorkoutActivityContent {
        running(
            WorkoutActivityContent.Step(
                name: "Recover", place: "Step 3 / 8 · round 1/3", target: "zone 2",
                since: Date().addingTimeInterval(-30), endsAt: Date().addingTimeInterval(90), key: "sample",
                canMove: true, next: "Active · 800 m"))
    }

    private static var untimedStep: WorkoutActivityContent {
        running(
            WorkoutActivityContent.Step(
                name: "Run 800 m", place: "Step 2 / 8 · round 1/3", target: "zone 3–4",
                since: Date().addingTimeInterval(-95), key: "sample", canMove: true, next: "Recovery · 2:00"))
    }

    private static var lastStep: WorkoutActivityContent {
        running(
            WorkoutActivityContent.Step(
                name: "Cool-down", place: "Step 8 / 8", since: Date().addingTimeInterval(-200), key: "sample",
                canMove: false),
            paused: 754)
    }

    private static var waitingStep: WorkoutActivityContent {
        running(
            WorkoutActivityContent.Step(
                name: "Warm-up", place: "Step 1 / 8", key: "sample", canMove: true, next: "Active · 800 m"))
    }

    /// Roughly the compact island, and the minimal one beside another activity.
    private var compact: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Dynamic Island, compact and minimal")
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array([Self.resting, Self.long].enumerated()), id: \.offset) { _, content in
                    compactRow(content)
                }
            }
            .foregroundStyle(Color.white)
            .environment(\.colorScheme, .dark)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.gallerySample("compact"))
        }
    }

    private func compactRow(_ content: WorkoutActivityContent) -> some View {
        HStack(spacing: 12) {
            HStack {
                ActivityIslandSymbol(content: content)
                Spacer()
                ActivityIslandTime(content: content, isStale: false)
            }
            .padding(.horizontal, 12)
            .frame(width: 230, height: 37)
            .background(Color.black, in: Capsule())
            ActivityIslandMinimal(content: content, isStale: false)
                .frame(width: 37, height: 37)
                .background(Color.black, in: Circle())
        }
    }

    private func lockScreen(
        _ title: String, _ name: String, content: WorkoutActivityContent, isStale: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading(title)
            WorkoutLockScreenView(content: content, sessionId: Self.session, isStale: isStale)
                .background(ActivityColor.background)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.line))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AccessibilityID.gallerySample(name))
        }
    }

    /// Roughly the expanded island, which is always dark.
    private func island(_ content: WorkoutActivityContent, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Dynamic Island, expanded")
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ActivityIslandTitle(content: content, isStale: false)
                    Spacer()
                    ActivityIslandTime(content: content, isStale: false, isExpanded: true)
                        .font(.title2.weight(.heavy))
                }
                ActivityIslandBottom(content: content, sessionId: Self.session, isStale: false)
            }
            .padding(16)
            .background(Color.black, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
            .environment(\.colorScheme, .dark)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.gallerySample(name))
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.bold))
            .foregroundStyle(Theme.muted)
    }
}
#endif
