import Observation

/// Counts the writes made from this app. Screens reload their views when it moves.
@MainActor
@Observable
final class DataChanges {
    private(set) var revision = 0

    func changed() {
        revision += 1
    }
}

/// What a screen's load task is keyed on.
struct LoadKey: Hashable {
    let userId: String
    let revision: Int
}
