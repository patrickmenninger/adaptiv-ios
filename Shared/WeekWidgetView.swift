import AdaptivKit
import SwiftUI
import WidgetKit

enum WeekWidgetKind {
    static let name = "WeekWidget"
}

enum WidgetKinds {
    static let daysToGo = "DaysToGo"
    static let consistency = "Consistency"
    static let weeksInARow = "WeeksInARow"
    static let morning = "Morning"
    static let hrv = "Hrv"
    static let extras = [daysToGo, consistency, weeksInARow, morning, hrv]
}

/// The medium weekly widget, also shown as the preview on the Widgets page. Laid out for 338 × 158 points and
/// scaled to the space, so nothing moves with the text size.
struct WeekWidgetView: View {
    let state: WeekWidgetState
    @Environment(\.widgetRenderingMode) private var renderingMode

    init(state: WeekWidgetState) {
        self.state = state
    }

    static let background = WidgetColor.background

    // A tinted Home Screen keeps only the opacity of each colour.
    private var isFullColor: Bool { renderingMode == .fullColor }
    private var track: Color { isFullColor ? WidgetColor.track : .white.opacity(0.15) }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 338, proxy.size.height / 158)
            Group {
                if case .current(let content) = state {
                    week(content, scale)
                } else {
                    WidgetNotice(text: state.message ?? "")
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .foregroundStyle(WidgetColor.text)
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.accessibilityText)
    }

    private func week(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        VStack(spacing: 7 * s) {
            HStack(spacing: 7 * s) {
                Icon.week.view(18 * s).foregroundStyle(WidgetColor.blue).widgetAccentable()
                Text(content.title).font(.dm(15 * s, .bold))
                Spacer(minLength: 8 * s)
                Text(content.days).font(.dm(13 * s, .medium)).foregroundStyle(WidgetColor.muted)
            }
            .lineLimit(1)
            HStack(spacing: 8 * s) {
                rings(content, s)
                line(s)
                VStack(spacing: 0) {
                    ForEach(content.rows) { row in
                        sport(row, s).overlay(alignment: .top) {
                            if row.id != content.rows.first?.id {
                                Rectangle().fill(WidgetColor.line).frame(height: 1)
                            }
                        }
                    }
                }
                line(s)
                totals(content, s).frame(width: 64 * s)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(12 * s)
    }

    private func line(_ s: CGFloat) -> some View { Rectangle().fill(WidgetColor.line).frame(width: 1) }

    // MARK: - Rings

    private func rings(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        ZStack {
            // What is still to do of each sport, then what is done.
            ring(content.inner, radius: 44.6, s, color: { _ in track })
            ring(content.outer, radius: 44.6, s, color: \.color).widgetAccentable()
            ring(content.inner, radius: 34.6, s, color: \.color, opacity: isFullColor ? 1 : 0.5)
            if content.inner.isEmpty {
                Circle().stroke(track, lineWidth: 8 * s).frame(width: 89 * s, height: 89 * s)
            }
            Text(content.percent).font(.dm((content.isFullPercent ? 18 : 23) * s, .semibold)).lineLimit(1)
        }
        .frame(width: 98 * s, height: 98 * s)
    }

    private func ring(
        _ arcs: [WeekWidgetContent.Arc], radius: CGFloat, _ s: CGFloat,
        color: @escaping (WeekWidgetContent.Arc) -> Color, opacity: Double = 1
    ) -> some View {
        let circumference = 2 * Double.pi * Double(radius)
        let isFull = arcs.count == 1 && (arcs.first?.length ?? 0) >= 0.999
        return ZStack {
            ForEach(arcs) { arc in
                // A small gap between neighbours; a tiny share is still visible.
                let dash = isFull ? 1 : max(arc.length * circumference - 2, 0.6) / circumference
                Circle()
                    .trim(from: arc.start, to: min(arc.start + dash, 1))
                    .rotation(.degrees(-90))
                    .stroke(color(arc), lineWidth: 8 * s)
                    .opacity(opacity)
            }
        }
        .frame(width: 2 * radius * s, height: 2 * radius * s)
    }

    // MARK: - Sports and totals

    private func sport(_ row: WeekWidgetContent.Row, _ s: CGFloat) -> some View {
        HStack(spacing: 5 * s) {
            row.sport.icon.view(15 * s).foregroundStyle(row.sport.color).widgetAccentable()
            Text(row.label).font(.dm(13 * s, .medium))
            Spacer(minLength: 2 * s)
            (Text(row.completed).font(.dm(12 * s, .bold))
                + Text(" \(row.planned)").font(.dm(12 * s, .medium)).foregroundStyle(WidgetColor.muted))
                .layoutPriority(1)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxHeight: .infinity)
    }

    private func totals(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        VStack(spacing: 1 * s) {
            Icon.check.view(14 * s)
                .foregroundStyle(WidgetColor.blue)
                .frame(width: 24 * s, height: 24 * s)
                .overlay(Circle().strokeBorder(WidgetColor.blue, lineWidth: 1.4 * s))
                .widgetAccentable()
            Text(content.completed).font(.dm(22 * s, .semibold))
            Text("Completed").font(.dm(12 * s, .medium)).foregroundStyle(WidgetColor.muted)
            Text(content.badge)
                .font(.dm(12 * s, .bold))
                .foregroundStyle(WidgetColor.blue)
                .padding(.horizontal, 7 * s)
                .padding(.vertical, 3 * s)
                .background(isFullColor ? WidgetColor.pill : .white.opacity(0.15), in: Capsule())
                .padding(.top, 4 * s)
            if let untimed = content.untimed {
                Text(untimed).font(.dm(11 * s)).foregroundStyle(WidgetColor.muted)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

extension WeekWidgetContent.Arc {
    fileprivate var color: Color { sport.color }
}

extension WeekSummaryViewData.SportKey {
    fileprivate var color: Color {
        switch self {
        case .run: WidgetColor.token(.cRun)
        case .lift: WidgetColor.token(.cLift)
        case .swim: WidgetColor.token(.cSwim)
        case .bike: WidgetColor.token(.cBike)
        case .other: WidgetColor.token(.cOther)
        }
    }

    fileprivate var icon: Icon {
        switch self {
        case .run: .sportRun
        case .lift: .sportLifting
        case .swim: .sportSwim
        case .bike: .sportBike
        case .other: .sportOther
        }
    }
}
