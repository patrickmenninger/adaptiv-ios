import SwiftUI

/// The web app's logo mark (`lib/logo-mark.ts`): two strokes in a 60×40 box with an orange gradient.
struct LogoMark: View {
    var body: some View {
        ZStack {
            stroke(LogoPeak(), width: 6.5)
            stroke(LogoWave(), width: 4.5)
        }
        .frame(width: 72, height: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("adaptiv")
        .accessibilityAddTraits(.isImage)
    }

    private func stroke(_ shape: some Shape, width: CGFloat) -> some View {
        // The frame is the 60×40 box scaled by 1.2, and so are the widths.
        shape.stroke(
            LinearGradient(
                colors: [
                    Color(red: 0xF0 / 255.0, green: 0x61 / 255.0, blue: 0x3A / 255.0),
                    Color(red: 0xF7 / 255.0, green: 0xB3 / 255.0, blue: 0x4C / 255.0),
                ],
                startPoint: .bottomLeading, endPoint: .topTrailing),
            style: StrokeStyle(lineWidth: width * 1.2, lineCap: .round, lineJoin: .round))
    }
}

private func point(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
    CGPoint(x: rect.minX + x / 60 * rect.width, y: rect.minY + y / 40 * rect.height)
}

private struct LogoPeak: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: point(5, 36, in: rect))
        path.addLine(to: point(21, 5, in: rect))
        path.addLine(to: point(37, 36, in: rect))
        return path
    }
}

private struct LogoWave: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: point(3, 27, in: rect))
        path.addCurve(
            to: point(23, 24, in: rect), control1: point(10, 21, in: rect), control2: point(16, 28, in: rect))
        path.addCurve(
            to: point(41, 13, in: rect), control1: point(30, 20, in: rect), control2: point(34, 12, in: rect))
        path.addCurve(
            to: point(57, 9, in: rect), control1: point(48, 14, in: rect), control2: point(50, 17, in: rect))
        return path
    }
}
