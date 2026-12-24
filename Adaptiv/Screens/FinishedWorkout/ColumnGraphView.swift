import AdaptivKit
import SwiftUI

/// A number with the last times beside it, as bars or as a line.
struct ColumnGraphView: View {
    let graph: ColumnGraph
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var selected: Int?

    init(graph: ColumnGraph, color: Color) {
        self.graph = graph
        self.color = color
    }

    private static let height: CGFloat = 104

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: graph.title, detail: held?.label ?? graph.period)
            HStack(alignment: .firstTextBaseline) {
                (Text(held?.value ?? graph.value).font(.dm(38, .light)).foregroundStyle(Theme.foreground)
                    + Text(graph.unit.isEmpty ? "" : " \(graph.unit)").font(.dm(16)).foregroundStyle(Theme.muted))
                Spacer(minLength: 8)
                if let change = graph.change {
                    Text(change).font(.dm(14)).foregroundStyle(Theme.muted)
                        // It compares the last one only.
                        .opacity(held.map(\.isLast) ?? true ? 1 : 0)
                }
            }
            if graph.columns.count > 1 {
                (graph.isLine ? AnyView(line) : AnyView(bars)).padding(.top, 8)
                    .holdToRead($selected, columns: graph.columns.count)
                HStack(spacing: 8) {
                    ForEach(graph.columns) { column in
                        Text(column.label)
                            .font(.dm(12, isMarked(column) ? .bold : .regular))
                            .foregroundStyle(isMarked(column) ? Theme.foreground : Theme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            if let note = graph.note { Text(note).font(.dm(14)).foregroundStyle(Theme.muted).padding(.top, 4) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.7)) { isShown = true }
        }
    }

    private var held: ColumnGraph.Column? { graph.columns.first { $0.id == selected } }

    /// The one the finger is on, else the last.
    private func isMarked(_ column: ColumnGraph.Column) -> Bool { held.map { $0.id == column.id } ?? column.isLast }

    private var spoken: String {
        let past = graph.columns.map { "\($0.label): \($0.value)" }.joined(separator: ", ")
        return ["\(graph.title), \(graph.value) \(graph.unit)", graph.change, past].compactMap { $0 }
            .joined(separator: ". ")
    }

    private func number(_ column: ColumnGraph.Column) -> some View {
        Text(column.value)
            .font(.dm(12, isMarked(column) ? .bold : .regular))
            .foregroundStyle(isMarked(column) ? Theme.foreground : Theme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(graph.columns) { column in
                VStack(spacing: 5) {
                    number(column)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isMarked(column) ? color : color.opacity(0.3))
                        .frame(height: max(3, Self.height * column.height * (isShown ? 1 : 0)))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: Self.height + 20, alignment: .bottom)
    }

    private var line: some View {
        GeometryReader { proxy in
            let step = proxy.size.width / CGFloat(graph.columns.count)
            let points = graph.columns.map { column in
                CGPoint(
                    x: step * (CGFloat(column.id) + 0.5),
                    y: 22 + (Self.height - 30) * (1 - (isShown ? column.height : 0.5)))
            }
            Path { path in path.addLines(points) }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            ForEach(graph.columns) { column in
                let point = points[column.id]
                Circle().fill(color).frame(width: isMarked(column) ? 10 : 7).position(point)
                number(column).position(x: point.x, y: point.y - 15)
            }
        }
        .frame(height: Self.height)
    }
}

/// A name, its bar and its amount; the bars of a list can be compared.
struct AmountBars: View {
    let bars: [AmountBar]
    let color: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    init(bars: [AmountBar], color: Color) {
        self.bars = bars
        self.color = color
    }

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 12) {
            ForEach(bars) { bar in
                GridRow {
                    Text(bar.name).font(.dm(15)).foregroundStyle(Theme.foreground)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    if !typeSize.isAccessibilitySize {
                        GeometryReader { proxy in
                            Capsule().fill(Theme.soft).overlay(alignment: .leading) {
                                Capsule().fill(color).frame(width: proxy.size.width * bar.part)
                            }
                        }
                        .frame(height: 9)
                    }
                    Text(bar.value).font(.dm(15)).monospacedDigit().foregroundStyle(Theme.muted)
                        .gridColumnAlignment(.trailing)
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
