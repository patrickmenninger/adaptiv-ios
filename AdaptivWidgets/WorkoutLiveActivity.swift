import ActivityKit
import AdaptivKit
import SwiftUI
import WidgetKit

/// The running workout on the Lock Screen and in the Dynamic Island. The views are in Shared.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            WorkoutLockScreenView(
                content: context.state, sessionId: context.attributes.sessionId, isStale: context.isStale
            )
            .activityBackgroundTint(ActivityColor.background)
            .activitySystemActionForegroundColor(ActivityColor.text)
            .widgetURL(AppLink.session(context.attributes.sessionId).url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ActivityIslandTitle(content: context.state, isStale: context.isStale)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ActivityIslandTime(content: context.state, isStale: context.isStale, isExpanded: true)
                        .font(.title2.weight(.heavy))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ActivityIslandBottom(
                        content: context.state, sessionId: context.attributes.sessionId, isStale: context.isStale)
                }
            } compactLeading: {
                ActivityIslandSymbol(content: context.state)
            } compactTrailing: {
                ActivityIslandTime(content: context.state, isStale: context.isStale)
            } minimal: {
                ActivityIslandMinimal(content: context.state, isStale: context.isStale)
            }
            .widgetURL(AppLink.session(context.attributes.sessionId).url)
        }
    }
}
