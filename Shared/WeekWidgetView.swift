import AdaptivKit
import SwiftUI
import WidgetKit

enum WeekWidgetKind {
    static let name = "WeekWidget"
}

/// The medium weekly widget, also shown as the preview on the Widgets page. Laid out like the web
/// app's 1092 x 510 image and scaled to the space, so nothing moves with the text size. Always dark.
struct WeekWidgetView: View {
    let state: WeekWidgetState
    @Environment(\.widgetRenderingMode) private var renderingMode

    static let background = color(ThemeValue(0x141210))
    private static let accent = color(ThemeValue(0xF28C28))

    // A tinted Home Screen keeps only the opacity of each colour.
    private var isFullColor: Bool { renderingMode == .fullColor }
    private var track: Color { isFullColor ? Self.color(ThemeValue(0x2C2C30)) : .white.opacity(0.15) }
    private var divider: Color { isFullColor ? Self.color(ThemeValue(0x2E2B28)) : .white.opacity(0.2) }
    private var muted: Color { isFullColor ? Self.color(ThemeValue(0x9A9690)) : .white.opacity(0.7) }
    private var badgeFill: Color { isFullColor ? Self.color(ThemeValue(0x4A2A0C)) : .white.opacity(0.15) }
    private var rowText: Color { Self.color(ThemeValue(0xE6E2DC)) }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 1092, proxy.size.height / 510)
            Group {
                if case .current(let content) = state {
                    week(content, scale)
                } else {
                    notice(state.message ?? "")
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(.large)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.accessibilityText)
    }

    private func notice(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.system(size: 28))
                .foregroundStyle(Self.accent)
                .widgetAccentable()
            Text(message)
                .font(.system(size: 15, weight: .medium))
                .multilineTextAlignment(.center)
        }
        .padding(16)
    }

    private func week(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        VStack(spacing: 14 * s) {
            header(content, s)
            HStack(spacing: 0) {
                rings(content, s)
                verticalDivider(s)
                rows(content, s)
                    .frame(width: 384 * s)
                verticalDivider(s)
                totals(content, s)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 36 * s)
        .padding(.vertical, 32 * s)
    }

    private func header(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "calendar")
                .font(.system(size: 46 * s, weight: .semibold))
                .foregroundStyle(Self.accent)
                .widgetAccentable()
            Text(content.title)
                .font(.system(size: 50 * s, weight: .bold))
                .padding(.leading, 22 * s)
            Spacer(minLength: 16 * s)
            Text(content.days)
                .font(.system(size: 36 * s))
                .foregroundStyle(muted)
        }
        .lineLimit(1)
        .frame(height: 64 * s)
    }

    private func verticalDivider(_ s: CGFloat) -> some View {
        Rectangle()
            .fill(divider)
            .frame(width: max(2 * s, 0.5))
            .padding(.horizontal, 24 * s)
    }

    // MARK: - Rings

    private func rings(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        ZStack {
            ring(content.outer, radius: 132, s)
                .widgetAccentable()
            ring(content.inner, radius: 100, s, opacity: isFullColor ? 1 : 0.5)
            Text(content.percent)
                .font(.system(size: (content.isFullPercent ? 48 : 62) * s, weight: .bold))
                .lineLimit(1)
        }
        .frame(width: 300 * s, height: 300 * s)
    }

    /// `radius` is in the 300-wide square of the web app's drawing.
    private func ring(
        _ arcs: [WeekWidgetContent.Arc], radius: CGFloat, _ s: CGFloat, opacity: Double = 1
    ) -> some View {
        let circumference = 2 * Double.pi * Double(radius)
        let isFull = arcs.count == 1 && (arcs.first?.length ?? 0) >= 0.999
        return ZStack {
            Circle()
                .stroke(track, lineWidth: 26 * s)
            ForEach(arcs) { arc in
                // A gap of 6 between neighbours; a tiny share is still visible.
                let dash = isFull ? 1 : max(arc.length * circumference - 6, 1) / circumference
                Circle()
                    .trim(from: arc.start, to: min(arc.start + dash, 1))
                    .rotation(.degrees(-90))
                    .stroke(Self.color(arc.color), lineWidth: 26 * s)
                    .opacity(opacity)
            }
        }
        .frame(width: 2 * radius * s, height: 2 * radius * s)
    }

    // MARK: - Sports

    private func rows(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        VStack(spacing: 0) {
            ForEach(content.rows) { row in
                sportRow(row, s)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .top) {
                        if row.id != content.rows.first?.id {
                            Rectangle().fill(divider).frame(height: max(2 * s, 0.5))
                        }
                    }
            }
        }
    }

    private func sportRow(_ row: WeekWidgetContent.Row, _ s: CGFloat) -> some View {
        HStack(spacing: 0) {
            Image(systemName: Self.symbol(row.sport))
                .font(.system(size: 32 * s, weight: .semibold))
                .foregroundStyle(Self.color(row.color))
                .frame(width: 58 * s, height: 58 * s)
                .background(Self.color(row.color).opacity(0.2), in: Circle())
                .widgetAccentable()
            Text(row.label)
                .foregroundStyle(rowText)
                .padding(.leading, 14 * s)
            Spacer(minLength: 8 * s)
            HStack(alignment: .firstTextBaseline, spacing: 6 * s) {
                Text(row.completed).fontWeight(.bold)
                Text(row.planned).foregroundStyle(muted)
            }
            .layoutPriority(1)
        }
        .font(.system(size: 40 * s))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    // MARK: - Totals

    private func totals(_ content: WeekWidgetContent, _ s: CGFloat) -> some View {
        VStack(spacing: 0) {
            Image(systemName: "checkmark")
                .font(.system(size: 34 * s, weight: .bold))
                .frame(width: 76 * s, height: 76 * s)
                .overlay(Circle().strokeBorder(.white, lineWidth: 4 * s))
            Text(content.completed)
                .font(.system(size: 68 * s, weight: .bold))
                .padding(.top, 8 * s)
            Text("Completed")
                .font(.system(size: 30 * s))
                .foregroundStyle(muted)
            Text(content.badge)
                .font(.system(size: (content.isNothingPlanned ? 26 : 28) * s, weight: .bold))
                .foregroundStyle(Self.accent)
                .widgetAccentable()
                .padding(.horizontal, 14 * s)
                .padding(.vertical, 8 * s)
                .background(badgeFill, in: Capsule())
                .padding(.top, 14 * s)
            if let untimed = content.untimed {
                Text(untimed)
                    .font(.system(size: 30 * s))
                    .foregroundStyle(muted)
                    .padding(.top, 10 * s)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private static func symbol(_ sport: WeekSummaryViewData.SportKey) -> String {
        switch sport {
        case .run: "figure.run"
        case .lift: "dumbbell"
        case .swim: "figure.pool.swim"
        case .bike: "figure.outdoor.cycle"
        case .other: "bolt"
        }
    }

    private nonisolated static func color(_ value: ThemeValue) -> Color {
        Color(.sRGB, red: value.red, green: value.green, blue: value.blue, opacity: value.alpha)
    }
}
