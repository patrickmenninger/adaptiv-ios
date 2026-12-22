import Foundation

/// What the Calendar is asked to show: the web app's `view` and `date` address.
public struct CalendarSelection: Sendable, Hashable {
    public var mode: CalendarViewMode
    /// Any day of the wanted week or month; nil for today.
    public var date: CalendarDate?

    public init(mode: CalendarViewMode = .week, date: CalendarDate? = nil) {
        self.mode = mode
        self.date = date
    }

    public var requestMode: CalendarViewData.Mode {
        mode == .month ? .month : .week
    }
}

/// What to draw for a selection.
public enum CalendarContent: Sendable, Equatable {
    /// Nothing has been loaded yet.
    case loading
    /// The wanted range could not be loaded, and nothing covers it.
    case failed(UserFacingError)
    /// - `isCurrent`: false while moving, when this is the range shown before. Only the days it
    ///   really covers may be drawn.
    /// - `notice`: a failed refresh of a range already shown.
    case range(CalendarViewData, isCurrent: Bool, notice: UserFacingError?)

    public var view: CalendarViewData? {
        if case .range(let view, _, _) = self { view } else { nil }
    }
}

/// The Calendar's answers, in memory only: `done` carries Garmin's values (rule P34-2).
///
/// A few recent ranges are kept so that going back is instant; they are dropped for another user
/// and after a write. Only the newest request's answer is taken.
public struct CalendarState: Sendable {
    static let limit = 6

    private struct Loaded: Sendable {
        let mode: CalendarViewMode
        let data: CalendarViewData

        func covers(_ selection: CalendarSelection, today: CalendarDate?) -> Bool {
            guard mode == selection.mode else { return false }
            guard let date = selection.date ?? today else { return false }
            switch mode {
            // A month answer also holds days of its neighbours, but only one month's grid.
            case .month: return data.date.year == date.year && data.date.month == date.month
            case .week: return date >= data.from && date <= data.to
            }
        }
    }

    /// Oldest first.
    private var ranges: [Loaded] = []
    private var shown: CalendarViewData?
    private var answered: (selection: CalendarSelection, data: CalendarViewData)?
    private var failure: (selection: CalendarSelection, error: UserFacingError)?
    private var requested = CalendarSelection()
    private var latest = 0
    private var userId: String?
    private var revision = 0

    public private(set) var isFetching = false
    /// The profile's date of the newest answer.
    public private(set) var today: CalendarDate?
    /// The profile's week start of the newest answer, so that a week that failed to load is still named.
    public private(set) var weekStart: WeekStart?

    public init() {}

    /// Call before a request. Another user drops everything; a write drops every range but the one
    /// of `selection`, which stays on the screen while it is read again.
    public mutating func identify(userId: String, revision: Int, selection: CalendarSelection) {
        if userId != self.userId {
            let request = latest
            self = CalendarState()
            latest = request + 1
            self.userId = userId
            self.revision = revision
        } else if revision != self.revision {
            self.revision = revision
            forgetRanges(keeping: selection)
        }
    }

    /// Drops every range but the one of `selection`: after a write, a refresh or a return to the app.
    public mutating func forgetRanges(keeping selection: CalendarSelection) {
        ranges = cached(selection).map { [$0] } ?? []
        answered = nil
    }

    /// - Returns: the number that goes back into `succeed` or `fail`.
    public mutating func begin(_ selection: CalendarSelection) -> Int {
        latest += 1
        requested = selection
        isFetching = true
        failure = nil
        if let range = cached(selection) { shown = range.data }
        return latest
    }

    public mutating func succeed(_ data: CalendarViewData, request: Int) {
        guard request == latest else { return }
        isFetching = false
        today = data.today
        weekStart = data.weekStart
        shown = data
        answered = (requested, data)
        ranges.removeAll { $0.mode == requested.mode && $0.data.from == data.from }
        ranges.append(Loaded(mode: requested.mode, data: data))
        if ranges.count > Self.limit { ranges.removeFirst(ranges.count - Self.limit) }
    }

    /// - Parameter error: Nil for a cancelled request.
    public mutating func fail(_ error: UserFacingError?, request: Int) {
        guard request == latest else { return }
        isFetching = false
        failure = error.map { (requested, $0) }
    }

    private func cached(_ selection: CalendarSelection) -> Loaded? {
        ranges.last { $0.covers(selection, today: today) }
    }

    public func content(for selection: CalendarSelection) -> CalendarContent {
        let error = failure?.selection == selection ? failure?.error : nil
        // An answer that does not cover what was asked for still is the answer: its other days are blank.
        let current = cached(selection)?.data ?? (answered?.selection == selection ? answered?.data : nil)
        if let current { return .range(current, isCurrent: true, notice: error) }
        if let error { return .failed(error) }
        if let shown { return .range(shown, isCurrent: false, notice: nil) }
        return .loading
    }
}
