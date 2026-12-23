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

    /// Roughly the compact island, and the minimal one beside another activity.
    private var compact: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Dynamic Island, compact and minimal")
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array([Self.resting, Self.long].enumerated()), id: \.offset) { _, content in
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
            }
            .foregroundStyle(Color.white)
            .environment(\.colorScheme, .dark)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(AccessibilityID.gallerySample("compact"))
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
