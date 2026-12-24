import AdaptivKit
import SwiftUI

/// The last 12 weeks, a square per day, with the share of planned sessions done and the streak.
struct ConsistencySection: View {
    let summary: CalendarConsistencySummary

    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric(relativeTo: .caption) var size: CGFloat = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Consistency") {
                Text("Last 12 weeks")
                    .font(.app(.caption, .bold))
                    .foregroundStyle(Theme.muted2)
            }
            content
        }
    }

    @ViewBuilder private var content: some View {
        switch summary {
        case .loading:
            placeholder
        case .unavailable:
            Text("Consistency could not be loaded right now.")
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        case .figures(let figures):
            loaded(figures)
        }
    }

    private var placeholder: some View {
        HStack(spacing: 4) {
            ForEach(0..<12, id: \.self) { _ in
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Theme.faint)
                            .frame(width: size, height: size)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Consistency loading")
    }

    private func loaded(_ figures: CalendarConsistencySummary.Figures) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 18))
        return layout {
            squares(figures)
            VStack(alignment: .leading, spacing: 12) {
                figure(figures.percent, "planned sessions done")
                figure(figures.streak, "on-plan streak")
            }
        }
    }

    private func squares(_ figures: CalendarConsistencySummary.Figures) -> some View {
        HStack(spacing: 4) {
            ForEach(figures.weeks.indices, id: \.self) { week in
                VStack(spacing: 4) {
                    ForEach(figures.weeks[week], id: \.date) { day in
                        ConsistencySquare(kind: day.kind)
                            .frame(width: size, height: size)
                    }
                }
            }
        }
        // Twelve columns cannot grow further.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figures.accessibilityLabel)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.app(.title2, .heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            Text(label)
                .font(.app(.caption, .semibold))
                .foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Told apart by shape as well as colour: filled, outlined, half filled, dashed.
private struct ConsistencySquare: View {
    let kind: ConsistencyCellKind

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 3)
    }

    var body: some View {
        switch kind {
        case .done:
            shape.fill(Theme.structureText)
        case .missed:
            shape.strokeBorder(Theme.accentText, lineWidth: 1.5)
        case .partial:
            UpperHalf()
                .fill(Theme.structureText)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Theme.accentText, lineWidth: 1.5))
        case .planned:
            shape.strokeBorder(Theme.muted2, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
        case .rest:
            shape.fill(Theme.cell)
        case .future:
            shape.fill(Theme.faint).opacity(0.5)
        }
    }
}

/// The triangle above the diagonal.
private struct UpperHalf: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
