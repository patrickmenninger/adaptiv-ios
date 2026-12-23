import AdaptivKit
import SwiftUI

@main
struct AdaptivApp: App {
    @State private var session: SessionModel
    /// Nil only with a configuration error.
    @State private var workout: WorkoutCoordinator?

    init() {
        let dependencies = AppDependencies.live()
        _session = State(initialValue: SessionModel(dependencies: dependencies))
        var workout: WorkoutCoordinator?
        // Here, before any scene: a button of the Live Activity may launch the app in the background.
        if case .success(let loaded) = dependencies { workout = WorkoutCoordinator.launch(logs: loaded.logs) }
        _workout = State(initialValue: workout)
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(session)
                .environment(workout)
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if UITestMode.showsActivityGallery {
            ActivityGallery()
        } else {
            RootView()
        }
        #else
        RootView()
        #endif
    }
}
