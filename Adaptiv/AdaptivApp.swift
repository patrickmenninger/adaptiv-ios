import AdaptivKit
import SwiftUI

@main
struct AdaptivApp: App {
    @State private var session: SessionModel
    /// Nil only with a configuration error.
    @State private var workout: WorkoutCoordinator?
    @State private var link = OpenedLink.shared
    private let crashes: CrashReporter?

    init() {
        NavigationBarLook.apply()
        let dependencies = AppDependencies.live()
        _session = State(initialValue: SessionModel(dependencies: dependencies))
        var workout: WorkoutCoordinator?
        // Here, before any scene: a button of the Live Activity may launch the app in the background.
        var crashes: CrashReporter?
        if case .success(let loaded) = dependencies {
            workout = WorkoutCoordinator.launch(logs: loaded.logs)
            #if !DEBUG
            crashes = CrashReporter(api: loaded.api)
            #endif
        }
        self.crashes = crashes
        _workout = State(initialValue: workout)
    }

    var body: some Scene {
        WindowGroup {
            root
                .environment(session)
                .appTheme()
                .font(.app(.body))
                .environment(workout)
                .environment(link)
                .onOpenURL { url in
                    // Signed out, the app just opens, and the address is not kept for after a sign-in.
                    if session.state == .signedOut { return }
                    link.open(url)
                }
                .onChange(of: session.state) { _, state in
                    if state == .signedOut {
                        link.sessionId = nil
                        link.opensWeight = false
                    }
                }
        }
    }

    @ViewBuilder private var root: some View {
        #if DEBUG
        if UITestMode.showsActivityGallery {
            ActivityGallery()
        } else if UITestMode.showsDesign {
            DesignGallery()
        } else {
            RootView()
        }
        #else
        RootView()
        #endif
    }
}
