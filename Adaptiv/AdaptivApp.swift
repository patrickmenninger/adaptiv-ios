import SwiftUI

@main
struct AdaptivApp: App {
    @State private var session = SessionModel(dependencies: AppDependencies.live())

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .appTheme()
        }
    }
}
