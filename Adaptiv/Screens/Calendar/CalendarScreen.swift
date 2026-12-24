import AdaptivKit
import SwiftUI

/// The week as a list with today open in a blue panel, or the month as rings with the consistency under it. A
/// tap on a day opens it as a card.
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
    /// Opened once the start sheet is gone.
    @State private var startedSession: UUID?

    var body: some View {
        VStack(spacing: 0) {
            UnderlineTabs(tabs: [(.week, "Week"), (.month, "Month")], selection: mode, fills: true)
                .padding(.horizontal, 22)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    page
                }
                .padding(.bottom, 16)
            }
            .refreshable { await refresh() }
        }
        .screenBackground()
        .ownTop()
        .task(id: loadRequest) { await load() }
        .task(id: loadKey) { await loadReview() }
        .onReturnToForeground { returnedToForeground() }
        .popup(
            isPresented: showsDay, title: openDay.map { CalendarText.popupTitle($0.date) } ?? "",
            subtitle: openDay.flatMap { daySummary($0.date)?.line }
        ) {
            if let openDay { dayCard(openDay.date) }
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

    /// Another view of the same date.
    private var mode: Binding<CalendarViewMode> {
        Binding {
            navigator.calendar.mode
        } set: { mode in
            guard mode != navigator.calendar.mode else { return }
            Usage.count(mode == .month ? .calendarMonth : .calendarWeek)
            navigator.calendar = CalendarSelection(mode: mode, date: navigator.calendar.date)
        }
    }

    private var showsDay: Binding<Bool> {
        Binding { openDay != nil } set: { if !$0 { openDay = nil } }
    }

    @ViewBuilder private var page: some View {
        let selection = navigator.calendar
        let content = model.state.content(for: selection)
        let header = CalendarHeaderSummary(selection, view: content.view, weekStart: model.state.weekStart)
        CalendarRangeLine(
            summary: header, mode: selection.mode, today: model.state.today, view: content.view)
        switch content {
        case .loading:
            LoadingCards(count: 4).padding(.horizontal, 22)
        case .failed(let error):
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
                .padding(.horizontal, 22)
        case .range(let view, _, let notice):
            if let notice {
                refreshNotice(notice).padding(.horizontal, 22)
            }
            if let date = header.date {
                range(view, date: date)
            }
        }
    }

    @ViewBuilder private func range(_ view: CalendarViewData, date: CalendarDate) -> some View {
        let today = model.state.today ?? view.today
        let items = review.value?.items ?? []
        if navigator.calendar.mode == .week {
            if let week = CalendarWeekSummary(date: date, today: today, view: view, review: items) {
                WeekList(
                    week: week, unit: view.distanceUnit, isBusy: running(view) != nil,
                    openDay: { openDay = DayContext(date: $0) },
                    openReview: { reviewContext = CalendarReviewContext(item: $0, view: view) })
            }
        } else {
            if let month = CalendarMonthSummary(date: date, today: today, view: view, review: items) {
                MonthGridView(month: month) { day in
                    Usage.count(.calendarDay)
                    openDay = DayContext(date: day)
                }
                .padding(.horizontal, 22)
            }
            if let training = view.training, let map = CalendarHeatMap(training, today: today) {
                ConsistencySection(map: map).padding(.horizontal, 22).padding(.top, 34)
            }
        }
    }

    private func running(_ view: CalendarViewData?) -> UUID? {
        StartRules.running(activeSession.value, page: view?.activeSessionId)
    }

    private func daySummary(_ date: CalendarDate) -> CalendarDaySummary? {
        guard let view = model.state.content(for: navigator.calendar).view else { return nil }
        return CalendarDaySummary(
            date: date, today: model.state.today ?? view.today, view: view, review: review.value?.items ?? [])
    }

    @ViewBuilder private func dayCard(_ date: CalendarDate) -> some View {
        let view = model.state.content(for: navigator.calendar).view
        if let view, let day = daySummary(date) {
            DayCard(
                day: day, isToday: date == model.state.today ?? view.today, isRunning: running(view) != nil,
                unit: view.distanceUnit,
                open: { route in afterPopup { navigator.open(route) } },
                add: { afterPopup { navigator.open(.newWorkout(date)) } },
                openReview: { item in afterPopup { reviewContext = CalendarReviewContext(item: item, view: view) } },
                start: {
                    let replaceable = StartRules.replaceable(view.entries, today: date)
                    afterPopup {
                        if let id = running(view) {
                            navigator.open(.session(id))
                        } else {
                            startRequest = StartRequest(replaceable: replaceable)
                        }
                    }
                })
        } else {
            LoadingCards(count: 2)
        }
    }

    /// A page or a sheet cannot open over the popup, so it waits until that is gone.
    private func afterPopup(_ action: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            action()
        }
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
                    .font(.app(.subheadline, .medium))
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
