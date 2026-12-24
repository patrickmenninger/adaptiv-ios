import AdaptivKit
import SwiftUI

/// "Garmin activity to review · Running 3.3 km · 20:10": opens the review sheet.
struct ReviewRow: View {
    let items: [GarminReviewViewData.Item]
    let unit: DistanceUnit
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.app(.footnote, .semibold))
                        .foregroundStyle(Theme.foreground)
                    if items.count == 1, let item = items.first {
                        Text(ActivityText.reviewSummary(item, unit: unit).short)
                            .font(.app(.footnote).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote, .semibold))
                    .foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.reviewRow)
    }

    private var title: String {
        items.count == 1 ? "Garmin activity to review" : "\(items.count) Garmin activities to review"
    }
}
