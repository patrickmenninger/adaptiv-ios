import AdaptivKit
import SwiftUI

/// The web app's Today screen as one scrolling page: header, recovery, today, this week and the goal.
struct HomeScreen: View {
    /// What the review sheet was opened with, so that it does not change while Home reloads behind it.
    private struct ReviewContext: Identifiable {
        let id = UUID()
        let distanceUnit: DistanceUnit
        let timeZone: String
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    @State private var model = HomeModel()
    @State private var review = RemoteViewModel<GarminReviewViewData>()
    @State private var reviewContext: ReviewContext?
    @State private var startRequest: StartRequest?
    /// Opened once the start sheet is gone.
    @State private var startedSession: UUID?
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Home")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .sheet(item: $reviewContext) { context in
            ReviewSheet(review: review, distanceUnit: context.distanceUnit, timeZone: context.timeZone)
        }
        .sheet(item: $startRequest, onDismiss: openStarted) { request in
            StartWorkoutSheet(replaceable: request.replaceable) { startedSession = $0 }
        }
    }

    private func openStarted() {
        guard let id = startedSession else { return }
        startedSession = nil
        navigator.open(.session(id))
    }

    @ViewBuilder private var content: some View {
        if let content = model.state.visibleContent {
            HomeContent(
                view: content.value,
                isFromAnotherDay: content.isFromAnotherDay,
                error: model.state.error,
                reviewItems: review.value?.items ?? [],
                openReview: {
                    reviewContext = ReviewContext(
                        distanceUnit: content.value.distanceUnit, timeZone: content.value.timezone)
                },
                retry: { retry() },
                running: StartRules.running(activeSession.value, page: content.value.activeSessionId),
                startWorkout: {
                    // A copy from an earlier day names that day's workouts, which cannot be replaced.
                    startRequest = StartRequest(
                        replaceable: content.isFromAnotherDay ? [] : StartRules.replaceable(content.value))
                })
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        // Read here, on the main actor: the child task below does not run on it.
        let reviewModel = review
        async let activities = reviewModel.load(userId: userId, api: dependencies.api)
        await model.load(userId: userId, dependencies: dependencies, revision: changes.revision, force: force)
        _ = await activities
    }

    /// Pull to refresh and "Try again": everything Home shows. The work is not tied to the gesture's
    /// task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task {
            guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
                return
            }
            let bar = activeSession
            async let running = bar.load(userId: userId, api: dependencies.api)
            await load(force: true)
            _ = await running
        }.value
    }

    private func retry() {
        Task { await refresh() }
    }
}
