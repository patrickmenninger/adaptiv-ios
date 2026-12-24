import AdaptivKit
import SwiftUI

/// The body diagram (decorative) and the list of sets per muscle that says the same.
struct MusclesSection: View {
    let summary: MuscleSummary
    var title = "Muscles targeted"
    /// The exercises without muscle data lead to the library, where they are set.
    var linksToExercises = false

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            if summary.isEmpty {
                Text("No sets yet, so no muscles to show.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            } else {
                HStack(spacing: 16) {
                    BodyFigureView(regions: BodyFigure.front, summary: summary, label: "Front")
                    BodyFigureView(regions: BodyFigure.back, summary: summary, label: "Back")
                }
                if !summary.rows.isEmpty {
                    list
                }
                if !summary.unknown.isEmpty {
                    unknown
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder private var unknown: some View {
        let text = "Muscles not set for: \(summary.unknown.joined(separator: ", "))"
        if linksToExercises {
            NavigationLink(value: AppRoute.exercises) {
                Text("\(text) — \(Text("edit in Exercises").underline())")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            Text(text)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        }
    }

    private var list: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 0) {
            Text("Sets per muscle. Weighted (calculated) = primary sets + half of secondary sets.")
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 4)
            ForEach(summary.rows, id: \.muscle) { row in
                layout {
                    Text(MuscleSummary.label(row.muscle))
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(row.detail)
                        .font(.app(.caption).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 8)
                .overlay(alignment: .top) {
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct BodyFigureView: View {
    let regions: [BodyFigure.Region]
    let summary: MuscleSummary
    let label: String

    /// The part of the 200 × 400 box that is drawn.
    private static let box = CGRect(x: 20, y: 6, width: 160, height: 390)

    var body: some View {
        VStack(spacing: 4) {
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
                context.fill(
                    Path(ellipseIn: CGRect(x: 85, y: 13, width: 30, height: 36)), with: .color(Theme.soft2))
            }
            .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
            .frame(maxWidth: 150)
            .accessibilityHidden(true)
            Text(label)
                .font(.app(.caption2))
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func draw(in context: GraphicsContext) {
        context.fill(Self.path(BodyFigure.silhouette), with: .color(Theme.soft2))
        for region in regions {
            let shade = summary.shade(region.muscle)
            let path = Self.path(region.path)
            context.fill(path, with: .color(shade > 0 ? Theme.cLift.opacity(shade) : Theme.cell))
            context.stroke(path, with: .color(Theme.bg), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))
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
