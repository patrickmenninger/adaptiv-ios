import AdaptivKit
import SwiftUI

/// The front or the back of the body, each muscle in its colour. Decorative: what it shows is said in words beside it.
struct BodyFigureView: View {
    let regions: [BodyFigure.Region]
    /// The parts that are no muscle.
    let base: Color
    /// Between the muscles.
    let line: Color
    let fill: (Muscle) -> Color

    /// The part of the 200 × 400 box that is drawn.
    private static let box = CGRect(x: 20, y: 6, width: 160, height: 390)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / Self.box.width, size.height / Self.box.height)
            context.translateBy(
                x: (size.width - Self.box.width * scale) / 2, y: (size.height - Self.box.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -Self.box.minX, y: -Self.box.minY)
            draw(in: context)
            var mirrored = context
            mirrored.translateBy(x: 200, y: 0)
            mirrored.scaleBy(x: -1, y: 1)
            draw(in: mirrored)
            context.fill(Path(ellipseIn: CGRect(x: 85, y: 13, width: 30, height: 36)), with: .color(base))
        }
        .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext) {
        context.fill(Self.path(BodyFigure.silhouette), with: .color(base))
        for region in regions {
            let path = Self.path(region.path)
            context.fill(path, with: .color(fill(region.muscle)))
            context.stroke(path, with: .color(line), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))
        }
    }

    private static func path(_ data: String) -> Path {
        var path = Path()
        for element in BodyFigure.elements(data) ?? [] {
            switch element {
            case .move(let x, let y):
                path.move(to: CGPoint(x: x, y: y))
            case .line(let x, let y):
                path.addLine(to: CGPoint(x: x, y: y))
            case .curve(let x1, let y1, let x2, let y2, let x, let y):
                path.addCurve(
                    to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            case .quad(let x1, let y1, let x, let y):
                path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x1, y: y1))
            case .close:
                path.closeSubpath()
            }
        }
        return path
    }
}
