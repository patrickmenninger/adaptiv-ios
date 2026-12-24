import AdaptivKit
import SwiftUI
import UIKit
import WidgetKit

/// "Open Adaptiv" where there is nothing to show.
struct WidgetNotice: View {
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Icon.week.view(26).foregroundStyle(WidgetColor.blue).widgetAccentable()
            Text(text).font(.dm(14, .medium)).foregroundStyle(WidgetColor.text).multilineTextAlignment(.center)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dynamicTypeSize(.large)
    }
}

// MARK: - Days to go

struct DaysToGoView: View {
    let goal: WidgetExtras.Goal?
    let today: CalendarDate?
    let isWide: Bool

    var body: some View {
        if let goal, let today, let days = DaysToGo(goal, today: today) {
            HStack(spacing: 0) {
                number(days, goal)
                if isWide { week(goal, today) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(days.name), \(days.number) \(days.words)\(isWide ? goal.thisWeek.map { ". This week \($0)" } ?? "" : "")")
        } else {
            WidgetNotice(text: "Set a goal with a date in Adaptiv.")
        }
    }

    private func number(_ days: DaysToGo, _ goal: WidgetExtras.Goal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 0)
            Text(days.number).font(.dm(58, .light))
            Text(days.words).font(.dm(13, .medium)).padding(.top, 1)
            Text(days.name).font(.dm(16, .bold)).padding(.top, 3)
        }
        .widgetText()
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: isWide ? 138 : .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            GeometryReader { proxy in
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.48, green: 0.58, blue: 0.7), Color(red: 0.2, green: 0.27, blue: 0.37)],
                        startPoint: .top, endPoint: .bottom)
                    if let image = GoalPictures.image(goal.id, source: goal.picture, width: 600) {
                        Image(uiImage: image).resizable().scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    }
                    LinearGradient(
                        stops: [
                            .init(color: Self.night.opacity(0.12), location: 0),
                            .init(color: Self.night.opacity(0.58), location: 0.42),
                            .init(color: Self.night.opacity(0.88), location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
            }
        }
    }

    private static let night = Color(red: 6 / 255, green: 16 / 255, blue: 38 / 255)

    private func week(_ goal: WidgetExtras.Goal, _ today: CalendarDate) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("This week").font(.dm(14, .semibold)).foregroundStyle(WidgetColor.muted)
            Text(goal.thisWeek ?? "–").font(.dm(20, .light)).foregroundStyle(WidgetColor.text)
            GeometryReader { proxy in
                let count = max(goal.weeks.count, 1)
                let gap: CGFloat = count > 30 ? 1 : 1.6
                let width = max(1, (proxy.size.width - gap * CGFloat(count - 1)) / CGFloat(count))
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(goal.weeks, id: \.start) { week in
                        ZStack(alignment: .bottom) {
                            Capsule().fill(WidgetColor.token(.planBar))
                                .frame(height: max(2, proxy.size.height * (week.planned ?? 0)))
                            Capsule().fill(WidgetColor.token(.doneBar))
                                .frame(height: proxy.size.height * min(1, week.done))
                                .widgetAccentable()
                        }
                        .frame(width: min(width, 9))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            HStack {
                Text(goal.phase ?? "").font(.dm(12, .bold)).foregroundStyle(WidgetColor.text)
                Spacer(minLength: 4)
                if let date = goal.targetDate {
                    Text(HomeText.dayMonth(date)).font(.dm(12)).foregroundStyle(WidgetColor.muted)
                }
            }
        }
        .widgetText()
        .padding(16)
    }
}

// MARK: - Consistency

struct ConsistencyWidgetView: View {
    enum Style {
        /// The last weeks as squares.
        case squares
        /// "16 weeks" in a row.
        case row
        /// Half a year, over the width.
        case wide
    }

    let training: WidgetExtras.Training?
    let today: CalendarDate?
    let style: Style

    var body: some View {
        if let today, let consistency = Consistency(training, today: today) {
            Group {
                switch style {
                case .squares: squares(consistency.columns.suffix(8), gap: 2.6, radius: 4)
                case .row: row(consistency)
                case .wide: wide(consistency)
                }
            }
            .padding(style == .squares ? 14 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(consistency.weeksInARow) weeks in a row, \(consistency.thisWeek) of \(consistency.goalDays) days this week")
        } else {
            WidgetNotice(text: "Open Adaptiv to fill this widget.")
        }
    }

    private func squares(_ columns: ArraySlice<[Int?]>, gap: CGFloat, radius: CGFloat) -> some View {
        GeometryReader { proxy in
            let count = CGFloat(max(columns.count, 1))
            let size = min(
                (proxy.size.width - gap * (count - 1)) / count, (proxy.size.height - gap * 6) / 7)
            HStack(spacing: gap) {
                ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                    VStack(spacing: gap) {
                        ForEach(Array(column.enumerated()), id: \.offset) { _, level in
                            RoundedRectangle(cornerRadius: min(radius, size * 0.28), style: .continuous)
                                .fill(level.map(WidgetColor.heat) ?? .clear)
                                .frame(width: size, height: size)
                        }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func row(_ consistency: Consistency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("In a row").font(.dm(14, .semibold)).foregroundStyle(WidgetColor.muted)
            (Text(consistency.weeksInARow).font(.dm(50, .light)).foregroundStyle(WidgetColor.text)
                + Text(consistency.weeksInARow == "1" ? " week" : " weeks").font(.dm(14, .medium))
                .foregroundStyle(WidgetColor.muted))
                .padding(.top, 4)
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                ForEach(0..<consistency.goalDays, id: \.self) { day in
                    Capsule().fill(day < consistency.thisWeek ? WidgetColor.token(.doneBar) : WidgetColor.track)
                        .frame(height: 8)
                }
            }
            Text("\(consistency.thisWeek) of \(consistency.goalDays) days this week")
                .font(.dm(13, .medium)).foregroundStyle(WidgetColor.muted).padding(.top, 7)
        }
        .widgetText()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func wide(_ consistency: Consistency) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                figure(consistency.daysPerWeek, "days a week")
                Spacer(minLength: 8)
                figure(consistency.weeksInARow, consistency.weeksInARow == "1" ? "week in a row" : "weeks in a row")
            }
            squares(consistency.columns[...], gap: 2.4, radius: 3)
        }
        .widgetText()
    }

    private func figure(_ number: String, _ words: String) -> some View {
        Text(number).font(.dm(26, .light)).foregroundStyle(WidgetColor.text)
            + Text(" \(words)").font(.dm(14, .medium)).foregroundStyle(WidgetColor.muted)
    }
}

// MARK: - The morning, on the Lock Screen

struct MorningWidgetView: View {
    enum Part {
        case workout, sleep, hrv
    }

    /// Nil when it is not of today: old numbers are never shown as this morning's.
    let morning: WidgetExtras.Morning?
    let part: Part

    var body: some View {
        switch part {
        case .workout: workout
        case .sleep: sleep
        case .hrv: hrv
        }
    }

    private var workout: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let next = morning?.workouts.first {
                HStack(spacing: 5) {
                    icon(next.type).view(16)
                    Text(next.time ?? "Today").font(.dm(13, .semibold))
                }
                .opacity(0.9)
                Text(next.title).font(.dm(17, .bold)).widgetAccentable()
                if let detail = next.detail, !detail.isEmpty { Text(detail).font(.dm(13, .medium)).opacity(0.9) }
            } else {
                Text("Adaptiv").font(.dm(13, .semibold)).opacity(0.9)
                Text(morning == nil ? "Open to see today" : "Nothing left today").font(.dm(16, .bold))
            }
        }
        .widgetText()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func icon(_ type: String) -> Icon {
        switch type {
        case "strength": .sportLifting
        case "run": .sportRun
        case "bike": .sportBike
        case "swim": .sportSwim
        default: .sportOther
        }
    }

    private var sleep: some View {
        Gauge(value: morning?.sleepScore ?? 0, in: 0...100) {
            Text("sleep")
        } currentValueLabel: {
            Text(morning?.sleepScore.map { "\(Int($0.rounded()))" } ?? "–")
        }
        .gaugeStyle(.accessoryCircular)
        .accessibilityLabel(
            morning?.sleepScore.map { "Garmin sleep score \(Int($0.rounded()))" } ?? "No sleep score yet")
    }

    private var hrv: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(morning?.hrvMs.map { "\(Int($0.rounded()))" } ?? "–").font(.dm(22, .semibold)).widgetAccentable()
                Text("HRV").font(.dm(12, .semibold)).opacity(0.85)
            }
        }
        .widgetText()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(morning?.hrvMs.map { "Heart rate variability \(Int($0.rounded())) milliseconds" } ?? "No HRV yet")
    }
}
