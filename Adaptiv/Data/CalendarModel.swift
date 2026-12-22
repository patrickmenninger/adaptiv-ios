import AdaptivKit
import Observation

/// The Calendar's answers, never written to the device. The rules are in `CalendarState`.
@MainActor
@Observable
final class CalendarModel {
    private(set) var state = CalendarState()

    func load(_ selection: CalendarSelection, userId: String, api: APIClient, revision: Int) async {
        state.identify(userId: userId, revision: revision, selection: selection)
        let request = state.begin(selection)
        do {
            let view = try await api.read(
                ViewRequest<CalendarViewData>.calendar(selection.requestMode, date: selection.date))
            try Task.checkCancellation()
            state.succeed(view, request: request)
        } catch {
            state.fail(UserFacingError(error), request: request)
        }
    }

    /// Before a refresh: what is kept of other ranges may be out of date.
    func forgetOtherRanges(keeping selection: CalendarSelection) {
        state.forgetRanges(keeping: selection)
    }
}
