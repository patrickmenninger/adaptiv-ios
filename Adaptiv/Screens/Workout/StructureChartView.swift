import AdaptivKit
import SwiftUI

/// The web app's cardio structure chart: one bar per step, width = time, height = intensity.
struct StructureChartView: View {
    let layout: StructureChart.Layout
    let labels: StructureChart.AxisLabels
    let color: Color
    /// Drawn over the bars, in the layout's box.
    var line: [StructureChart.Point] = []
    var lineLabel: String?
    var showsCaption = true
    /// The progress of each bar while the workout runs; empty: not running.
    var states: [StepState] = []
    /// The place across the chart a finger is on, in thousandths.
    @Binding var place: Int?

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Canvas { context, size in
                // The layout is in a 350 × 92 box that is scaled to the width, as the web app's SVG is.
                let scale = size.width / layout.width
                context.scaleBy(x: scale, y: scale)
                for (index, bar) in layout.bars.enumerated() {
                    let radius = max(0, min(3, bar.width / 2, bar.height))
                    let path = Path(
                        roundedRect: CGRect(x: bar.x, y: bar.y, width: bar.width, height: bar.height),
                        cornerRadii: RectangleCornerRadii(topLeading: radius, topTrailing: radius))
                    context.fill(path, with: fill(bar, at: index))
                    if !bar.durationKnown {
                        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    }
                }
                if let first = line.first {
                    var path = Path()
                    path.move(to: CGPoint(x: first.x, y: first.y))
                    for point in line.dropFirst() { path.addLine(to: CGPoint(x: point.x, y: point.y)) }
                    context.stroke(
                        path, with: .color(Theme.structureText), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                }
                if let place {
                    let x = layout.width * Double(place) / 1000
                    context.fill(
                        Path(CGRect(x: x - 0.5, y: 0, width: 1, height: layout.height)), with: .color(Theme.muted))
                    if let point = Self.nearest(line, to: x) {
                        context.fill(
                            Path(ellipseIn: CGRect(x: point.x - 4.5, y: point.y - 4.5, width: 9, height: 9)),
                            with: .color(Theme.structureText))
                    }
                }
            }
            .aspectRatio(layout.width / layout.height, contentMode: .fit)
            .holdToRead($place) { point, size in size.width > 0 ? Int(point.x / size.width * 1000) : nil }
            .accessibilityElement()
            .accessibilityLabel(
                [StructureChart.summary(layout), lineLabel].compactMap { $0 }.joined(separator: ". "))
            .accessibilityIdentifier(AccessibilityID.workoutChart)
            axis
            let caption = StructureChart.caption(layout)
            if showsCaption && !caption.isEmpty {
                Text(caption)
                    .font(.dm(12))
                    .foregroundStyle(Theme.muted2)
            }
        }
    }

    /// The step at a place, and the line's point there.
    static func reading(
        _ place: Int, layout: StructureChart.Layout, line: [StructureChart.Point]
    ) -> (step: Int?, point: StructureChart.Point?) {
        let x = layout.width * Double(place) / 1000
        return (layout.bars.lastIndex { $0.x <= x }, nearest(line, to: x))
    }

    private static func nearest(_ line: [StructureChart.Point], to x: Double) -> StructureChart.Point? {
        line.min { abs($0.x - x) < abs($1.x - x) }
    }

    private func fill(_ bar: StructureChart.Bar, at index: Int) -> GraphicsContext.Shading {
        let isWork = bar.kind == .work
        let state = states.indices.contains(index) ? states[index] : nil
        switch state {
        case .current: return .color(Theme.accent)
        case .done: return .color(color.opacity(isWork ? 0.9 : 0.35))
        case .todo: return .color(color.opacity(isWork ? 0.22 : 0.12))
        // Pale under a line, which is what matters then.
        case nil: return .color(color.opacity(!line.isEmpty ? (isWork ? 0.35 : 0.2) : isWork ? 1 : 0.35))
        }
    }

    @ViewBuilder private var axis: some View {
        let entries = [labels.start, labels.middle, labels.end]
        if entries.contains(where: { $0 != nil }) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(entries.compactMap { $0 }.enumerated()), id: \.offset) { _, text in
                        label(text)
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    label(labels.start ?? "")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    label(labels.middle ?? "")
                        .multilineTextAlignment(.center)
                        .layoutPriority(1)
                    label(labels.end ?? "")
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.dm(12, .bold))
            .foregroundStyle(Theme.muted2)
    }
}
