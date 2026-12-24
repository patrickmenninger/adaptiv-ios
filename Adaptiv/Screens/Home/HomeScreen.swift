import AdaptivKit
import SwiftUI

/// Last night on the blue sky, and today on a card over it. The card swipes down to the recovery graphs; a
/// swipe up brings the goal.
struct HomeScreen: View {
    /// What the review sheet was opened with, so that it does not change while Home reloads behind it.
    private struct ReviewContext: Identifiable {
        let id = UUID()
        let distanceUnit: DistanceUnit
        let timeZone: String
    }

    private enum Move {
        case card, goal
    }

    /// The rows move with the finger, so letting go of the card looks like a tap on the one it started on.
    private final class Taps {
        var isMoving = false
        var movedUntil = Date.distantPast

        var areOff: Bool { isMoving || Date.now.timeIntervalSince(movedUntil) < 0.3 }
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    @Environment(AppNavigator.self) private var navigator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = HomeModel()
    @State private var recovery = RecoveryModel()
    @State private var review = RemoteViewModel<GarminReviewViewData>()
    @State private var reviewContext: ReviewContext?
    @State private var startRequest: StartRequest?
    /// Opened once the start sheet is gone.
    @State private var startedSession: UUID?
    @State private var showsNotices = false

    /// 0: the card covers the graphs. 1: only its title shows.
    @State private var lowered: CGFloat = 0
    /// 0: Home. 1: the goal's page.
    @State private var goalShown: CGFloat = 0
    @State private var move: Move?
    @State private var taps = Taps()
    /// Also false when the system takes the drag away, which has no end of its own.
    @GestureState private var isDragging = false
    @State private var headerHeight: CGFloat = 200
    @State private var titleHeight: CGFloat = 90
    @State private var isAtTop = true
    @State private var isAtBottom = false

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let way = max(height - headerHeight - titleHeight, 1)
            ZStack(alignment: .top) {
                Sky()
                    .overlay(alignment: .top) {
                        // Night fades to blue where the card begins, so that the two stay apart.
                        LinearGradient(colors: [Theme.skyEdge.opacity(0), Theme.skyEdge], startPoint: .top, endPoint: .bottom)
                            .frame(height: 120)
                            .offset(y: headerHeight + way * lowered - 80)
                    }
                header
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 + 14 }
                RecoveryGraphs(
                    state: recovery.state, shown: lowered, retry: { Task { await loadRecovery(force: true) } }
                )
                .padding(.top, headerHeight)
                .padding(.bottom, titleHeight)
                .allowsHitTesting(lowered == 1)
                .accessibilityHidden(lowered == 0)
                card(room: way)
                    .padding(.top, headerHeight + way * lowered)
                if goalShown > 0 {
                    GoalPane(goalID: goal?.id, close: { settle(goal: 0) }, drag: goalDrag(height))
                        .offset(y: height * (1 - goalShown))
                        .transition(.identity)
                }
            }
            .environment(
                \.homeDrag,
                HomeDrag(gesture: { cardDrag(way: way, height: height) }, tap: { if !taps.areOff { $0() } }))
        }
        .background(Theme.bg.ignoresSafeArea())
        .ownTop()
        .topOnSky()
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .onChange(of: isDragging) { _, isDragging in
            if !isDragging, move != nil { letGo(lowered: isLowered, goal: false) }
        }
        .onChange(of: lowered) { old, new in if new == 1, old < 1 { Usage.count(.recovery) } }
        .onChange(of: goalShown) { old, new in if new == 1, old < 1 { Usage.count(.goal) } }
        .sheet(item: $reviewContext) { context in
            ReviewSheet(review: review, distanceUnit: context.distanceUnit, timeZone: context.timeZone)
        }
        .sheet(item: $startRequest, onDismiss: openStarted) { request in
            StartWorkoutSheet(replaceable: request.replaceable) { startedSession = $0 }
        }
        .popup(isPresented: $showsNotices, title: "Notices") {
            HomeNotices(
                notice: view?.keyNotice, reviewItems: review.value?.items ?? [], unit: view?.distanceUnit ?? .km,
                generalNote: view.flatMap { TodaySummary($0).generalNote }, openReview: openReview)
        }
    }

    private var content: ViewState<HomeViewData>.Content? { model.state.visibleContent }
    private var view: HomeViewData? { content?.value }
    private var goal: HomeGoal? { view?.goal }

    // MARK: - Parts

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(view.map { HomeText.longHeaderDate($0.today) } ?? " ")
                    .font(.dm(17, .medium))
                Spacer()
                Button {
                    showsNotices = true
                } label: {
                    Icon.bell.view(20)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            if hasNotices { Circle().fill(Theme.skyLow).frame(width: 8, height: 8).padding(10) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(hasNotices ? "Notices, new" : "Notices")
                .accessibilityIdentifier(AccessibilityID.homeNotices)
            }
            LastNight(summary: view.map(RecoverySummary.init))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.top, 2)
    }

    /// `room` is the height under the card's title.
    private func card(room: CGFloat) -> some View {
        VStack(spacing: 0) {
            CardTitle(
                title: content?.isFromAnotherDay == true
                    ? DateText.formatCalendarDate(view?.today.description ?? "", style: .weekday) : "Today",
                subtitle: view.map { TodaySummary($0).doneText ?? "Nothing planned" },
                running: running, canStart: view != nil, start: { if !taps.areOff { startWorkout() } }
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
            .contentShape(Rectangle())
            .modifier(HomeDragged())
            .accessibilityAction(named: lowered == 0 ? "Show recovery" : "Show today") {
                settle(lowered: lowered == 0 ? 1 : 0)
            }
            .accessibilityAction(named: "Show goal") { settle(goal: 1) }
            ScrollView {
                cardContent
                    .padding(.horizontal, 22)
                    .padding(.bottom, 16)
                    // At least the whole card, so that the week keeps to its bottom.
                    .frame(maxWidth: .infinity, minHeight: room.rounded(.down), alignment: .topLeading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollDisabled(move != nil || lowered > 0)
            .onScrollGeometryChange(for: [Bool].self) { scroll in
                [
                    scroll.contentOffset.y + scroll.contentInsets.top <= 1,
                    scroll.contentOffset.y + scroll.containerSize.height
                        >= scroll.contentSize.height + scroll.contentInsets.bottom - 1,
                ]
            } action: { _, places in
                isAtTop = places[0]
                isAtBottom = places[1]
            }
            .modifier(HomeDragged())
            .opacity(1 - min(lowered * 3, 1))
        }
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
                .fill(Theme.bg)
                .shadow(color: Color(red: 4 / 255, green: 18 / 255, blue: 44 / 255).opacity(0.2), radius: 15, y: -10)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    @ViewBuilder private var cardContent: some View {
        if let content {
            HomeContent(
                view: content.value, isFromAnotherDay: content.isFromAnotherDay, error: model.state.error,
                retry: { Task { await load(force: true) } }, showGoal: { settle(goal: 1) })
        } else if let error = model.state.error {
            ErrorView(
                title: error.title, message: error.message,
                retry: error.isRetryable ? { Task { await load(force: true) } } : nil)
        } else {
            LoadingCards(count: 3)
        }
    }

    // MARK: - Notices and start

    private var hasNotices: Bool {
        view?.keyNotice != nil || review.value?.items.isEmpty == false || view?.generalNote != nil
    }

    private func openReview() {
        guard let view else { return }
        reviewContext = ReviewContext(distanceUnit: view.distanceUnit, timeZone: view.timezone)
    }

    private var running: UUID? { StartRules.running(activeSession.value, page: view?.activeSessionId) }

    private func startWorkout() {
        if let running {
            navigator.open(.session(running))
            return
        }
        guard let content else { return }
        // A copy from an earlier day names that day's workouts, which cannot be replaced.
        startRequest = StartRequest(
            replaceable: content.isFromAnotherDay ? [] : StartRules.replaceable(content.value))
    }

    private func openStarted() {
        guard let id = startedSession else { return }
        startedSession = nil
        navigator.open(.session(id))
    }

    // MARK: - Swipes

    private func cardDrag(way: CGFloat, height: CGFloat) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .updating($isDragging) { _, isDragging, _ in isDragging = true }
                .onChanged { value in
                    let distance = value.translation.height
                    if move == nil {
                        guard abs(distance) > abs(value.translation.width) else { return }
                        // From inside the list only where it ends; the card's title always moves.
                        if lowered == 1 {
                            if distance < 0 { move = .card }
                        } else if distance > 0, isAtTop {
                            move = .card
                        } else if distance < 0, isAtBottom {
                            move = .goal
                        }
                    }
                    taps.isMoving = move != nil
                    switch move {
                    case .card: lowered = clamp((isLowered ? 1 : 0) + distance / way)
                    case .goal: goalShown = clamp(-distance / height)
                    case nil: break
                    }
                }
                .onEnded { value in
                    let thrown = value.predictedEndTranslation.height
                    letGo(
                        lowered: isLowered ? thrown >= -way * 0.35 : thrown > way * 0.35, goal: thrown < -height * 0.3)
                })
    }

    private func letGo(lowered: Bool, goal: Bool) {
        switch move {
        case .card: settle(lowered: lowered ? 1 : 0)
        case .goal: settle(goal: goal ? 1 : 0)
        case nil: break
        }
        if move != nil { taps.movedUntil = .now }
        taps.isMoving = false
        move = nil
    }

    /// The goal's page follows the finger back down.
    private func goalDrag(_ height: CGFloat) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .onChanged { goalShown = clamp(1 - max($0.translation.height, 0) / height) }
                .onEnded { settle(goal: $0.predictedEndTranslation.height > height * 0.3 ? 0 : 1) })
    }

    @State private var isLowered = false

    private func settle(lowered target: CGFloat) {
        isLowered = target == 1
        withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.12)) { lowered = target }
        if target == 1 { Task { await loadRecovery() } }
    }

    private func settle(goal target: CGFloat) {
        // It has to be there before it can move in.
        if target == 1, goalShown == 0 { goalShown = 0.001 }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.08)) { goalShown = target }
    }

    private func clamp(_ value: CGFloat) -> CGFloat { min(max(value, 0), 1) }

    // MARK: - Loading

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
        // Ready before the first swipe.
        await loadRecovery(force: force)
    }

    private func loadRecovery(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        recovery.select(.week)
        await recovery.load(userId: userId, dependencies: dependencies, force: force)
    }
}

/// Home's drag, handed to the parts of the card that take it.
struct HomeDrag {
    let gesture: () -> AnyGesture<DragGesture.Value>
    /// Does what a tap on the card asks for, unless the finger was moving the card.
    let tap: (() -> Void) -> Void
}

extension EnvironmentValues {
    @Entry var homeDrag: HomeDrag?
}

private struct HomeDragged: ViewModifier {
    @Environment(\.homeDrag) private var drag

    func body(content: Content) -> some View {
        if let drag {
            content.simultaneousGesture(drag.gesture())
        } else {
            content
        }
    }
}

/// "Today", how much of it is done, and the way to start.
private struct CardTitle: View {
    let title: String
    let subtitle: String?
    let running: UUID?
    let canStart: Bool
    let start: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Capsule().fill(Theme.handle).frame(width: 40, height: 5)
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.dm(25, .bold)).foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle ?? " ").font(.dm(14)).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button(action: start) {
                    HStack(spacing: 8) {
                        Icon.play.view(15)
                        Text(running == nil ? "Start workout" : "Resume")
                    }
                }
                .buttonStyle(.pill())
                .disabled(!canStart)
                .accessibilityIdentifier(AccessibilityID.startWorkout)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .padding(.leading, 22)
        .padding(.trailing, 20)
    }
}
