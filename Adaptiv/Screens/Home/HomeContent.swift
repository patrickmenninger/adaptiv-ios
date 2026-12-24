import AdaptivKit
import SwiftUI

/// The loaded page. Each section copes with its own missing data.
struct HomeContent: View {
    let view: HomeViewData
    let isFromAnotherDay: Bool
    let error: UserFacingError?
    let reviewItems: [GarminReviewViewData.Item]
    let openReview: () -> Void
    let retry: () -> Void
    let running: UUID?
    let startWorkout: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HomeHeader(summary: HomeHeaderSummary(view, now: Date()))
            if let error {
                savedNotice(error)
            }
            RecoverySection(summary: RecoverySummary(view))
            if let notice = view.keyNotice {
                KeyNoticeRow(notice: notice, today: view.today)
            }
            TodaySection(
                summary: TodaySummary(view),
                // A copy from an earlier day is named by its date, not presented as today.
                title: isFromAnotherDay
                    ? DateText.formatCalendarDate(view.today.description, style: .weekday) : "Today",
                running: running, start: startWorkout)
            if !reviewItems.isEmpty {
                ReviewRow(items: reviewItems, unit: view.distanceUnit, open: openReview)
            }
            CoachPendingRow()
            WeekSection(summary: WeekSummary(view))
            GoalSection(
                goal: view.goal.map { GoalSummary($0, today: view.today) }, otherGoals: view.otherGoals)
        }
    }

    private func savedNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(
                tone: .warning,
                text: isFromAnotherDay
                    ? "Showing saved data from \(DateText.formatCalendarDate(view.today.description, style: .weekday)). \(error.message)"
                    : "Showing saved data. \(error.message)")
            if error.isRetryable {
                Button("Try again", action: retry)
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }
}

struct HomeHeader: View {
    let summary: HomeHeaderSummary
    @Environment(AppNavigator.self) private var navigator
    @ScaledMetric private var initialSize: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Button {
                    navigator.open(.calendar)
                } label: {
                    Text(summary.date)
                        .font(.app(.caption, .bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.muted2)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the calendar")
                Spacer()
                if let initial = summary.initial {
                    Text(initial)
                        .font(.app(.footnote, .heavy))
                        .foregroundStyle(.white)
                        .frame(width: initialSize, height: initialSize)
                        .background(Theme.structure, in: Circle())
                        .accessibilityHidden(true)
                }
            }
            Text(summary.title)
                .font(.app(.title, .heavy))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// The Garmin key warning, until it is dismissed for today.
struct KeyNoticeRow: View {
    let notice: KeyNotice
    let today: CalendarDate
    @Environment(AppNavigator.self) private var navigator
    @AppStorage(KeyNoticeDismissal.defaultsKey) private var dismissedOn = ""

    var body: some View {
        if dismissedOn != today.description {
            row
        }
    }

    private var color: Color {
        notice.state.value == .soon ? Theme.warn : Theme.danger
    }

    private var row: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 8) {
            Image(systemName: "bolt")
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(notice.message)
                .font(.app(.footnote))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Fix") { navigator.open(.integrations) }
                .font(.app(.footnote, .semibold))
                .underline()
                .foregroundStyle(color)
                .frame(minWidth: 44, minHeight: 44)
            Button {
                dismissedOn = today.description
            } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Dismiss for today")
            .accessibilityIdentifier(AccessibilityID.keyNoticeDismiss)
        }
        .buttonStyle(.plain)
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .background(Theme.soft, in: shape)
        .overlay(shape.strokeBorder(color.opacity(0.45), lineWidth: 1))
    }
}

/// The heading of a section with what sits on its right.
struct SectionHeading<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        layout {
            Text(title)
                .font(.app(.title2, .heavy))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            trailing()
        }
    }
}
