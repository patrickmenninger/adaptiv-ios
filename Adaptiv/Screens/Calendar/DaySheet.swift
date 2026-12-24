import AdaptivKit
import SwiftUI

/// One day of the month: what is on it, what waits for review, the night before, and the ways on.
///
/// The review sheet opens on top of this one, so this sheet presents it itself.
struct DaySheet: View {
    let date: CalendarDate
    let model: CalendarModel
    let review: RemoteViewModel<GarminReviewViewData>
    /// Closes this sheet and opens a screen.
    let open: (AppRoute) -> Void
    let openWeek: () -> Void
    /// The workout in progress, which blocks a start.
    let running: UUID?
    /// Closes this sheet and asks what to start; only offered on today.
    let start: ([StartRules.Replaceable]) -> Void

    @Environment(AppNavigator.self) var navigator
    @Environment(\.dismiss) var dismiss
    @Environment(\.dynamicTypeSize) var typeSize
    @State var reviewContext: CalendarReviewContext?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    content
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(CalendarText.dayTitle(date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.daySheetClose)
                }
            }
        }
        .tint(Theme.structureText)
        .sheet(item: $reviewContext) { context in
            ReviewSheet(
                review: review, distanceUnit: context.distanceUnit, timeZone: context.timeZone,
                onlyId: context.itemId, openActivity: { id in open(.activity(id)) })
        }
    }

    @ViewBuilder private var content: some View {
        if let view = model.state.content(for: navigator.calendar).view,
            let day = CalendarDaySummary(
                date: date, today: model.state.today ?? view.today, view: view,
                review: review.value?.items ?? [])
        {
            summary(day)
            entries(day)
            if !day.review.isEmpty {
                reviewBlock(day.review, view: view)
            }
            if let night = day.night {
                nightBlock(night)
            }
            buttons
            if date == model.state.today ?? view.today {
                StartWorkoutButton(
                    running: running, start: { start(StartRules.replaceable(view.entries, today: date)) },
                    open: { open(.session($0)) })
            }
        } else {
            LoadingCards()
        }
    }

    private func summary(_ day: CalendarDaySummary) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(day.line)
                .font(.app(.footnote, .semibold))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let chip = day.chip {
                Text(chip.text)
                    .font(.app(.caption, .bold))
                    .foregroundStyle(chip.isScored ? Theme.structureText : Theme.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.cell, in: Capsule())
            }
        }
    }

    private func entries(_ day: CalendarDaySummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if day.rows.isEmpty && !day.hasUnsupported {
                Text("No workouts on this day.")
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(day.rows) { row in
                Button {
                    open(AppRoute(row.target))
                } label: {
                    CalendarRowLabel(row: row)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityIdentifier(AccessibilityID.calendarEntry(row.id))
            }
            if day.hasUnsupported {
                Text("Something here needs a newer version of the app.")
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func reviewBlock(_ items: [GarminReviewViewData.Item], view: CalendarViewData) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            caption("From Garmin · to review")
            ForEach(items) { item in
                CalendarReviewLine(item: item, unit: view.distanceUnit) {
                    reviewContext = CalendarReviewContext(item: item, view: view)
                }
            }
        }
    }

    private func nightBlock(_ values: [CalendarDaySummary.Value]) -> some View {
        let columns = typeSize.isAccessibilitySize ? 2 : 4
        return VStack(alignment: .leading, spacing: 8) {
            caption("Night before · Garmin")
            Grid(alignment: .topLeading, horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: values.count, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(values[start..<min(start + columns, values.count)]) { value in
                            nightValue(value)
                        }
                    }
                }
            }
        }
    }

    private func nightValue(_ value: CalendarDaySummary.Value) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value.value)
                .font(.app(.headline, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            Text(value.label)
                .font(.app(.caption2, .bold))
                .foregroundStyle(Theme.muted2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value.label), \(value.value == "—" ? "no data" : value.value)")
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.app(.caption, .heavy))
            .foregroundStyle(Theme.muted)
            .accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button {
                open(.newWorkout(date))
            } label: {
                Text("+ Add workout")
                    .font(.app(.footnote, .bold))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .accessibilityIdentifier(AccessibilityID.daySheetAdd)
            Button(action: openWeek) {
                Text("Open day in week view")
                    .font(.app(.footnote, .bold))
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.primary, in: Capsule())
                    .contentShape(Capsule())
            }
            .accessibilityIdentifier(AccessibilityID.daySheetOpenWeek)
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }
}
