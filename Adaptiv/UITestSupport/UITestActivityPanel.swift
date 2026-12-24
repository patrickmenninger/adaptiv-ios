#if DEBUG
import AdaptivKit
import SwiftUI

/// In UI-test mode, the running workout's activity as the Lock Screen would draw it, with the content the
/// app last gave it: a UI test cannot press a button of a real activity. Its buttons run the real intents.
struct UITestActivityPanel: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            if let showing = UITestActivities.showing() {
                WorkoutLockScreenView(
                    content: showing.content, sessionId: showing.sessionId,
                    // As the system marks it when the rest or the timed step has ended.
                    isStale: (showing.content.resting?.endsAt ?? showing.content.step?.endsAt)
                        .map { $0 <= context.date } ?? false
                )
                .background(ActivityColor.background)
                .overlay(Rectangle().strokeBorder(Theme.line))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier(AccessibilityID.gallerySample("live"))
            }
        }
    }
}
#endif
