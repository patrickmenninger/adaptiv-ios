import SwiftUI
import WidgetKit

@main
struct AdaptivWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WeekWidget()
        DaysToGoWidget()
        ConsistencyWidget()
        WeeksInARowWidget()
        MorningWidget()
        HrvWidget()
        WorkoutLiveActivity()
    }
}
