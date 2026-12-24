import AdaptivKit
import SwiftUI

/// Every weekly review, newest first, page by page.
struct CoachReportsScreen: View {
    @State private var model: PagedViewModel<ReportsViewData>

    /// - Parameter before: Where the first page shown starts; nil for the newest.
    init(before: String?) {
        let model = PagedViewModel<ReportsViewData>(request: { .coachReports(before: $0) })
        model.show(before)
        _model = State(initialValue: model)
    }

    var body: some View {
        PagedListScreen(
            title: "Coach reviews", model: model, texts: .coachReviews,
            rowCount: { $0.rows.count },
            nextCursor: { $0.nextCursor },
            footer: { _ in "" },
            note: { _ in nil },
            afterLoad: { _, _, _ in }
        ) {
            Text("Every weekly review, newest first.")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        } rows: { page in
            CoachReviewRows(rows: page.rows.map { CoachReviewRow($0, timeZone: page.timezone) })
        }
    }
}
