import AdaptivKit
import SwiftUI

/// The seven days of a week. A plain stack, so that every day exists for VoiceOver.
struct WeekList: View {
    let week: CalendarWeekSummary
    let unit: DistanceUnit
    let openReview: (GarminReviewViewData.Item) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(week.days.enumerated()), id: \.element.id) { index, day in
                WeekDayView(day: day, unit: unit, openReview: openReview)
                    .overlay(alignment: .top) {
                        if needsRule(index) {
                            Rectangle()
                                .fill(Theme.line)
                                .frame(height: 1)
                        }
                    }
            }
        }
    }

    /// Today's box needs no line above or below it.
    private func needsRule(_ index: Int) -> Bool {
        index > 0 && !week.days[index].isToday && !week.days[index - 1].isToday
    }
}

private struct WeekDayView: View {
    let day: CalendarWeekDay
    let unit: DistanceUnit
    let openReview: (GarminReviewViewData.Item) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var railWidth: CGFloat = 44

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            rail
            VStack(alignment: .leading, spacing: 4) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, day.isToday ? 12 : 0)
        .background {
            if day.isToday {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.soft)
            }
        }
        .padding(.horizontal, day.isToday ? -12 : 0)
    }

    private var rail: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.weekday)
                .font(.caption2.weight(.bold))
                .foregroundStyle(day.isToday ? Theme.accentText : Theme.muted2)
            Text("\(day.date.day)")
                .font(.title3.weight(.heavy).monospacedDigit())
                .foregroundStyle(day.isToday ? Theme.accentText : Theme.foreground)
        }
        .frame(minWidth: railWidth, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.accessibilityLabel)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(AccessibilityID.calendarDay(day.date.description))
    }

    @ViewBuilder private var content: some View {
        if let entries = day.entries {
            if entries.isRestDay {
                restDay
            }
            ForEach(entries.rows) { row in
                NavigationLink(value: AppRoute(row.target)) {
                    CalendarRowLabel(row: row)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.calendarEntry(row.id))
            }
            if entries.hasUnsupported {
                Text("Something here needs a newer version of the app.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            ForEach(entries.review) { item in
                CalendarReviewLine(item: item, unit: unit) { openReview(item) }
                    .padding(.leading, typeSize.isAccessibilitySize ? 0 : 38)
            }
        } else {
            // Not loaded: a blank, never "Rest day".
            RoundedRectangle(cornerRadius: 8)
                .fill(Theme.cell)
                .frame(height: 40)
                .accessibilityElement()
                .accessibilityLabel("\(day.accessibilityLabel), not loaded")
        }
    }

    private var restDay: some View {
        HStack(spacing: 10) {
            Image(systemName: WorkoutStyle.symbol("other"))
                .foregroundStyle(Theme.muted2)
                .opacity(0.5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Rest day")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Theme.muted)
                Text("Recovery & mobility")
                    .font(.caption)
                    .foregroundStyle(Theme.muted2)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }
}
