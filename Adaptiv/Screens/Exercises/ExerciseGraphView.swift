import AdaptivKit
import SwiftUI

/// The volume of the last times as a line. The number is the last one, or the one a held finger is on.
struct ExerciseGraphView: View {
    let graph: ExerciseGraph
    @State private var held: Int?

    init(graph: ExerciseGraph) {
        self.graph = graph
    }

    private static let height: CGFloat = 150
    /// Beside the graph, for the numbers of its lines.
    private static let margin: CGFloat = 46

    private var point: ExerciseGraph.Point? { graph.points.first { $0.id == held } ?? graph.points.last }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: graph.title, detail: graph.period, size: 25)
            if let point {
                HStack(alignment: .firstTextBaseline) {
                    Text(
                        "\(Text(point.value).font(.dm(40, .light)).foregroundStyle(Theme.foreground)) \(Text(graph.unit).font(.dm(17)).foregroundStyle(Theme.muted))"
                    )
                    .monospacedDigit()
                    Spacer(minLength: 8)
                    Text(point.day).font(.dm(14, .medium)).foregroundStyle(Theme.muted)
                }
                .padding(.top, 6)
            }
            if graph.points.count > 1 {
                line.padding(.top, 12)
                HStack {
                    Text(graph.points.first?.day ?? "")
                    Spacer()
                    Text(graph.points.last?.day ?? "")
                }
                .font(.dm(12))
                .foregroundStyle(Theme.muted)
                .padding(.trailing, Self.margin - 8)
                .padding(.top, 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(graph.title), \(graph.period). "
                + graph.points.map { "\($0.day): \($0.value) \(graph.unit)" }.joined(separator: ", "))
    }

    private var line: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - Self.margin
            let step = width / CGFloat(graph.points.count)
            let y = { (height: Double) in 14 + (Self.height - 24) * (1 - height) }
            let places = graph.points.map { CGPoint(x: step * (CGFloat($0.id) + 0.5), y: y($0.height)) }
            ForEach(graph.lines) { line in
                Rectangle().fill(Theme.line).frame(width: width, height: 1)
                    .position(x: width / 2, y: y(line.height))
                Text(line.label).font(.dm(13)).monospacedDigit().foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: Self.margin - 6, alignment: .trailing)
                    .position(x: proxy.size.width - (Self.margin - 6) / 2, y: y(line.height))
            }
            Path { $0.addLines(places) }
                .stroke(Theme.cLift, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            ForEach(graph.points) { point in
                Circle().fill(Theme.cLift).frame(width: 7, height: 7).position(places[point.id])
            }
            if let point {
                let place = places[point.id]
                Rectangle().fill(Theme.cLift.opacity(0.45)).frame(width: 1, height: Self.height)
                    .position(x: place.x, y: Self.height / 2)
                Circle().fill(Theme.primary).frame(width: 9, height: 9)
                    .padding(3).background(Theme.bg, in: Circle())
                    .padding(2).background(Theme.primary, in: Circle())
                    .position(place)
            }
        }
        .frame(height: Self.height)
        .holdToRead($held, columns: graph.points.count, margin: Self.margin)
    }
}
