import Foundation
import Testing

@testable import AdaptivKit

private func d(_ text: String) -> CalendarDate { CalendarDate(text)! }
private let failure = UserFacingError(title: "No", message: "Not now.", isRetryable: true)

private func week(_ from: String, today: String = "2026-12-22") throws -> CalendarViewData {
    let start = d(from)
    let end = try CalendarMath.addDays(start, 6)
    return try decoded(
        CalendarViewData.self,
        from: edited("calendar-week") {
            $0["from"] = from
            $0["to"] = end.description
            $0["date"] = from
            $0["today"] = today
            $0["entries"] = [[String: Any]]()
        })
}

private let thisWeek = CalendarSelection()
private func selection(_ date: String) -> CalendarSelection { .init(mode: .week, date: d(date)) }

private func loaded(_ state: inout CalendarState, _ selection: CalendarSelection, _ data: CalendarViewData) {
    let request = state.begin(selection)
    state.succeed(data, request: request)
}

private func started() -> CalendarState {
    var state = CalendarState()
    state.identify(userId: "a", revision: 0, selection: thisWeek)
    return state
}

@Suite struct CalendarStateTests {
    @Test func firstLoadThenFailure() {
        var state = started()
        #expect(state.content(for: thisWeek) == .loading)
        let request = state.begin(thisWeek)
        state.fail(failure, request: request)
        #expect(state.content(for: thisWeek) == .failed(failure))
    }

    @Test func movingKeepsThePreviousRangeUntilTheNewOneAnswers() throws {
        var state = started()
        let first = try week("2026-12-21")
        loaded(&state, thisWeek, first)
        let next = selection("2026-12-29")
        _ = state.begin(next)
        #expect(state.content(for: next) == .range(first, isCurrent: false, notice: nil))
    }

    @Test func aFailedNewRangeIsAnErrorNotAnEmptyRange() throws {
        var state = started()
        loaded(&state, thisWeek, try week("2026-12-21"))
        let next = selection("2026-12-29")
        let request = state.begin(next)
        state.fail(failure, request: request)
        #expect(state.content(for: next) == .failed(failure))
        // The week that failed is still named.
        let header = CalendarHeaderSummary(
            next, view: state.content(for: next).view, weekStart: state.weekStart)
        #expect(header.title == "28 Dec – 3 Jan")
        #expect(header.totals == nil)
    }

    @Test func aFailedRefreshKeepsTheRangeWithANotice() throws {
        var state = started()
        let first = try week("2026-12-21")
        loaded(&state, thisWeek, first)
        let request = state.begin(thisWeek)
        state.fail(failure, request: request)
        #expect(state.content(for: thisWeek) == .range(first, isCurrent: true, notice: failure))
    }

    @Test func goingBackIsInstantAndTheLatestRequestWins() throws {
        var state = started()
        let first = try week("2026-12-21")
        let second = try week("2026-12-28")
        loaded(&state, thisWeek, first)
        let next = selection("2026-12-29")
        loaded(&state, next, second)
        let slow = state.begin(selection("2027-01-05"))
        let back = state.begin(selection("2026-12-22"))
        #expect(state.content(for: selection("2026-12-22")) == .range(first, isCurrent: true, notice: nil))
        state.succeed(try week("2027-01-04"), request: slow)
        #expect(state.isFetching)
        state.succeed(first, request: back)
        #expect(!state.isFetching)
        #expect(state.content(for: next) == .range(second, isCurrent: true, notice: nil))
        state.fail(failure, request: slow)
        #expect(state.content(for: next) == .range(second, isCurrent: true, notice: nil))
    }

    @Test func aWriteDropsEveryOtherRange() throws {
        var state = started()
        let first = try week("2026-12-21")
        let second = try week("2026-12-28")
        loaded(&state, thisWeek, first)
        let next = selection("2026-12-29")
        loaded(&state, next, second)
        state.identify(userId: "a", revision: 1, selection: next)
        #expect(state.content(for: next) == .range(second, isCurrent: true, notice: nil))
        #expect(state.content(for: thisWeek) == .range(second, isCurrent: false, notice: nil))
    }

    @Test func anotherUserDropsEverythingAndIgnoresOldAnswers() throws {
        var state = started()
        loaded(&state, thisWeek, try week("2026-12-21"))
        let old = state.begin(thisWeek)
        state.identify(userId: "b", revision: 0, selection: thisWeek)
        #expect(state.content(for: thisWeek) == .loading)
        state.succeed(try week("2026-12-21"), request: old)
        #expect(state.content(for: thisWeek) == .loading)
        #expect(state.today == nil)
    }

    @Test func aNewDayMovesTodaysWeek() throws {
        var state = started()
        let first = try week("2026-12-21", today: "2026-12-27")
        loaded(&state, thisWeek, first)
        state.forgetRanges(keeping: thisWeek)
        let second = try week("2026-12-28", today: "2026-12-28")
        loaded(&state, thisWeek, second)
        #expect(state.today == d("2026-12-28"))
        #expect(state.content(for: thisWeek) == .range(second, isCurrent: true, notice: nil))
    }

    @Test func anAnswerThatDoesNotCoverTheSelectionIsStillShown() throws {
        var state = started()
        let other = try week("2026-12-21")
        let next = selection("2027-03-01")
        loaded(&state, next, other)
        #expect(state.content(for: next) == .range(other, isCurrent: true, notice: nil))
    }

    @Test func onlyAFewRangesAreKept() throws {
        var state = started()
        var day = d("2026-01-05")
        var days: [CalendarDate] = []
        for _ in 0...CalendarState.limit {
            days.append(day)
            loaded(&state, .init(mode: .week, date: day), try week(day.description))
            day = try CalendarMath.addDays(day, 7)
        }
        _ = state.begin(.init(mode: .week, date: days[0]))
        guard case .range(_, let isCurrent, _) = state.content(for: .init(mode: .week, date: days[0])) else {
            Issue.record("Expected a placeholder")
            return
        }
        #expect(!isCurrent)
        #expect(
            state.content(for: .init(mode: .week, date: days[1]))
                == .range(try week(days[1].description), isCurrent: true, notice: nil))
    }

    @Test func aCancelledRequestShowsNoError() {
        var state = started()
        let request = state.begin(thisWeek)
        state.fail(nil, request: request)
        #expect(state.content(for: thisWeek) == .loading)
    }
}
