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

    static func icon(_ type: String) -> Icon {
        switch type {
        case "strength": .sportLifting
        case "run": .sportRun
        case "swim": .sportSwim
        case "bike": .sportBike
        default: .sportOther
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
