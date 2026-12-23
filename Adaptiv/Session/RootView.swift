import SwiftUI

struct RootView: View {
    @Environment(SessionModel.self) private var session

    var body: some View {
        @Bindable var session = session
        content
            .task(id: session.launchAttempt) { await session.run() }
            // iOS can lose a pending request; this schedules it again.
            .onReturnToForeground { Task { _ = await session.dependencies?.weighIn.status() } }
            .alert("Signed out", isPresented: $session.showsSignOutProblem) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The stored sign-in could not be removed from this iPhone.")
            }
    }

    @ViewBuilder private var content: some View {
        switch session.state {
        case .launching:
            LoadingCards()
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .screenBackground()
        case .signedOut:
            SignInView()
        case .signedIn:
            MainTabView()
        case .storageError:
            fullScreen {
                ErrorView(
                    title: "Sign-in storage unavailable",
                    message: "The saved sign-in could not be read. Nothing was deleted.",
                    retry: { session.retryLaunch() })
            }
        case .configurationError(let message):
            fullScreen {
                ErrorView(title: "This build is not set up correctly", message: message)
            }
        }
    }

    private func fullScreen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let inner = content()
        return GeometryReader { proxy in
            ScrollView {
                inner
                    .padding()
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
        .screenBackground()
    }
}
