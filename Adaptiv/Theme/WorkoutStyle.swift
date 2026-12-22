import SwiftUI

/// The colour and symbol of a workout type: "strength" or the cardio sport. An unknown type is grey,
/// never the accent colour.
enum WorkoutStyle {
    static func color(_ type: String) -> Color {
        switch type {
        case "strength": Theme.cLift
        case "run": Theme.cRun
        case "swim": Theme.cSwim
        case "bike": Theme.cBike
        default: Theme.cOther
        }
    }

    static func symbol(_ type: String) -> String {
        switch type {
        case "strength": "dumbbell"
        case "run": "figure.run"
        case "swim": "figure.pool.swim"
        case "bike": "figure.outdoor.cycle"
        default: "heart"
        }
    }

    /// The dot of a coach note. Its count and severity are also given in words.
    static func noteColor(_ severity: String) -> Color {
        switch severity {
        case "important": Theme.danger
        case "caution": Theme.warn
        default: Theme.accent
        }
    }
}
