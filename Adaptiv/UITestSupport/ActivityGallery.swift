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
                island(Self.resting)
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
            next: "Back Squat · Set 3 of 3")
    }

    private static var working: WorkoutActivityContent {
        WorkoutActivityContent(
            title: "Full Body Strength", clockStart: Date().addingTimeInterval(-754),
            next: "Barbell Row · Set 1 of 2")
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
    private func island(_ content: WorkoutActivityContent) -> some View {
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
            .accessibilityIdentifier(AccessibilityID.gallerySample("island"))
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.bold))
            .foregroundStyle(Theme.muted)
    }
}
#endif
