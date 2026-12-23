import AdaptivKit
import SwiftUI

/// The web app's Calendar tab: a week as a list or a month as a grid, with a sheet for one day.
struct CalendarScreen: View {
    private struct LoadRequest: Hashable {
        let key: LoadKey
        let selection: CalendarSelection
    }

    private struct DayContext: Identifiable {
        let date: CalendarDate
        var id: CalendarDate { date }
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var activeSession
    @State private var model = CalendarModel()
    @State private var review = RemoteViewModel<GarminReviewViewData>()
    @State private var openDay: DayContext?
    @State private var reviewContext: CalendarReviewContext?
    @State private var startRequest: StartRequest?
    /// Shown once the day sheet is gone.
    @State private var pendingStart: StartRequest?
    /// Opened once the start sheet is gone.
    @State private var startedSession: UUID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                page
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadRequest) { await load() }
        .task(id: loadKey) { await loadReview() }
        .onReturnToForeground { returnedToForeground() }
        .sheet(item: $openDay, onDismiss: presentStart) { day in
            daySheet(day.date)
        }
        .sheet(item: $startRequest, onDismiss: openStarted) { request in
            StartWorkoutSheet(replaceable: request.replaceable) { startedSession = $0 }
        }
        .sheet(item: $reviewContext) { context in
            ReviewSheet(
                review: review, distanceUnit: context.distanceUnit, timeZone: context.timeZone,
                onlyId: context.itemId)
        }
    }

    @ViewBuilder private var page: some View {
        let selection = navigator.calendar
        let content = model.state.content(for: selection)
        let header = CalendarHeaderSummary(selection, view: content.view, weekStart: model.state.weekStart)
        CalendarHeader(summary: header, mode: selection.mode, today: model.state.today)
        switch content {
        case .loading:
            LoadingCards(count: 4)
        case .failed(let error):
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        case .range(let view, let isCurrent, let notice):
            if let notice {
                refreshNotice(notice)
            }
            if let date = header.date {
                range(view, date: date, isCurrent: isCurrent)
            }
        }
    }

    @ViewBuilder private func range(_ view: CalendarViewData, date: CalendarDate, isCurrent: Bool) -> some View {
        let today = model.state.today ?? view.today
        let items = review.value?.items ?? []
        if navigator.calendar.mode == .week {
            if let week = CalendarWeekSummary(date: date, today: today, view: view, review: items) {
                WeekList(week: week, unit: view.distanceUnit) { item in
                    reviewContext = CalendarReviewContext(item: item, view: view)
                }
            }
        } else {
            if let month = CalendarMonthSummary(date: date, today: today, view: view, review: items) {
                MonthGridView(month: month) { day in
                    openDay = DayContext(date: day)
                }
            }
            ConsistencySection(summary: CalendarConsistencySummary(view: view, today: today, isCurrent: isCurrent))
        }
    }

    private func daySheet(_ date: CalendarDate) -> some View {
        DaySheet(
            date: date, model: model, review: review,
            open: { route in
                openDay = nil
                navigator.open(route)
            },
            openWeek: {
                navigator.calendar = CalendarSelection(mode: .week, date: date)
                openDay = nil
            },
            running: StartRules.running(
                activeSession.value, page: model.state.content(for: navigator.calendar).view?.activeSessionId),
            start: { replaceable in
                pendingStart = StartRequest(replaceable: replaceable)
                openDay = nil
            })
    }

    private func presentStart() {
        startRequest = pendingStart
        pendingStart = nil
    }

    private func openStarted() {
        guard let id = startedSession else { return }
        startedSession = nil
        navigator.open(.session(id))
    }

    private func refreshNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: "Could not refresh. Showing what was loaded before. \(error.message)")
            if error.isRetryable {
                Button("Try again") { retry() }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }

    // MARK: - Loading

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private var loadRequest: LoadRequest? {
        loadKey.map { LoadRequest(key: $0, selection: navigator.calendar) }
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(navigator.calendar, userId: userId, api: dependencies.api, revision: changes.revision)
    }

    /// A failure leaves the calendar without its review lines, or with those it had.
    private func loadReview() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await review.load(userId: userId, api: dependencies.api)
    }

    /// The day may have changed, so nothing kept is trusted.
    private func returnedToForeground() {
        model.forgetOtherRanges(keeping: navigator.calendar)
        Task { await load() }
        Task { await loadReview() }
    }

    /// Pull to refresh and "Try again". The work is not tied to the gesture's task, which SwiftUI may
    /// cancel when the page redraws.
    private func refresh() async {
        await Task {
            guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else {
                return
            }
            model.forgetOtherRanges(keeping: navigator.calendar)
            // Read here, on the main actor: the child tasks below do not run on it.
            let bar = activeSession
            let reviewModel = review
            async let running = bar.load(userId: userId, api: dependencies.api)
            async let activities = reviewModel.load(userId: userId, api: dependencies.api)
            await load()
            _ = await running
            _ = await activities
        }.value
    }

    private func retry() {
        Task { await refresh() }
    }
}

/// What the review sheet was opened with.
struct CalendarReviewContext: Identifiable {
    let id = UUID()
    let itemId: UUID
    let distanceUnit: DistanceUnit
    let timeZone: String

    init(item: GarminReviewViewData.Item, view: CalendarViewData) {
        itemId = item.id
        distanceUnit = view.distanceUnit
        timeZone = view.timezone
    }
}
