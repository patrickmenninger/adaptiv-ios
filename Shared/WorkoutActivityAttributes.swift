import ActivityKit
import AdaptivKit
import Foundation

/// The Live Activity of a running workout. What it shows is made in AdaptivKit, where it is tested.
/// Compiled into both the app, which starts it, and the widget extension, which draws it.
struct WorkoutActivityAttributes: ActivityAttributes {
    typealias ContentState = WorkoutActivityContent

    var sessionId: UUID
}
