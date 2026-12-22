import AdaptivKit
import SwiftUI

/// Symbol, title, detail and status of one entry, in the week list and the day sheet.
struct CalendarRowLabel: View {
    let row: CalendarRow
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var symbolWidth: CGFloat = 28

    var body: some View {
        HStack(spacing: 10) {
            symbol
                .frame(width: symbolWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title)
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Theme.foreground)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                Text(row.meta)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.muted)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                if typeSize.isAccessibilitySize {
                    status
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize {
                status
            }
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var symbol: some View {
        if let type = row.type {
            Image(systemName: WorkoutStyle.symbol(type))
                .foregroundStyle(WorkoutStyle.color(type))
                .opacity(row.isFaded ? 0.6 : 1)
        } else {
            Image(systemName: "flag.fill")
                .foregroundStyle(Theme.structureText)
        }
    }

    @ViewBuilder private var status: some View {
        if let status = row.status {
            if status == .done {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Theme.structureText)
            } else {
                Text(status.text)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(color(status))
            }
        }
    }

    private func color(_ status: CalendarRowStatus) -> Color {
        switch status {
        case .done: Theme.structureText
        case .skipped, .missed, .live, .paused: Theme.accentText
        case .other: Theme.muted2
        }
    }
}

/// "Running 3.3 km · 20:10   Review": an activity nothing has claimed.
struct CalendarReviewLine: View {
    let item: GarminReviewViewData.Item
    let unit: DistanceUnit
    let open: () -> Void

    var body: some View {
        let short = ActivityText.reviewSummary(item, unit: unit).short
        Button(action: open) {
            HStack(spacing: 12) {
                Text(short)
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Review")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.structureText)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(short), Review")
        .accessibilityIdentifier(AccessibilityID.calendarReview(item.id.uuidString.lowercased()))
    }
}
