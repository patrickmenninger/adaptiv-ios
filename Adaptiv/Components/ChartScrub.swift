import Charts
import SwiftUI
import UIKit

/// Every graph is read the same way: a held finger shows what is under it, and moving the finger moves on to what
/// is there. A drag that starts sideways reads at once; one that starts up or down scrolls the page. Letting go
/// brings the graph back as it was.
private struct Reading: ViewModifier {
    /// Where the finger is; nil when it let go.
    let moved: (CGPoint?) -> Void

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(HoldGesture(moved: report))
            .gesture(SidewaysDrag(moved: report))
    }

    private func report(_ point: CGPoint?) {
        #if DEBUG
            // A UI test can only look once its finger is gone.
            if point == nil, UITestMode.scenario != nil { return }
        #endif
        moved(point)
    }
}

private struct ChartScrub: ViewModifier {
    @Binding var selected: Int?
    /// The index shown for an x value.
    let index: (Double) -> Int?

    func body(content: Content) -> some View {
        content
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Color.clear.modifier(
                        Reading { location in
                            selected = location.flatMap { sample(at: $0, proxy: proxy, geometry: geometry) }
                        })
                }
            }
            .modifier(StartTick(isReading: selected != nil))
    }

    private func sample(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Int? {
        guard let anchor = proxy.plotFrame else { return nil }
        let frame = geometry[anchor]
        let x = min(max(location.x - frame.minX, 0), frame.width)
        guard let value = proxy.value(atX: x, as: Double.self) else { return nil }
        return index(value)
    }
}

private struct HoldToRead: ViewModifier {
    @Binding var selected: Int?
    let place: (CGPoint, CGSize) -> Int?

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { proxy in
                    Color.clear.modifier(
                        Reading { location in
                            selected = location.flatMap { point in
                                // A finger that slides off the graph stays on its edge.
                                let inside = CGPoint(
                                    x: min(max(point.x, 0), proxy.size.width),
                                    y: min(max(point.y, 0), proxy.size.height))
                                return place(inside, proxy.size)
                            }
                        })
                }
                .accessibilityHidden(true)
            }
            .modifier(StartTick(isReading: selected != nil))
    }
}

/// A light tick when the reading starts.
private struct StartTick: ViewModifier {
    let isReading: Bool

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: isReading) { _, isReading in isReading ? .selection : nil }
    }
}

extension View {
    /// For a chart with a numeric x axis.
    func chartScrub(selected: Binding<Int?>, index: @escaping (Double) -> Int?) -> some View {
        modifier(ChartScrub(selected: selected, index: index))
    }

    /// For a graph the app draws itself. `place` says what is at a point of it.
    func holdToRead(_ selected: Binding<Int?>, at place: @escaping (CGPoint, CGSize) -> Int?) -> some View {
        modifier(HoldToRead(selected: selected, place: place))
    }

    /// For a graph of `count` columns of the same width.
    func holdToRead(_ selected: Binding<Int?>, columns count: Int, margin: CGFloat = 0) -> some View {
        holdToRead(selected) { point, size in
            count > 0 && size.width > margin
                ? min(Int(point.x / (size.width - margin) * CGFloat(count)), count - 1) : nil
        }
    }
}

/// What the finger is on, over a graph without a title of its own that could say it.
struct ReadingTip: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.dm(14, .semibold).monospacedDigit())
                .foregroundStyle(Theme.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Theme.bg, in: Capsule())
                .overlay { Capsule().strokeBorder(Theme.line) }
                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// A finger that rests on a graph. Once it has, the page no longer scrolls under it.
private struct HoldGesture: UIGestureRecognizerRepresentable {
    let moved: (CGPoint?) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.15
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation)
        default: moved(nil)
        }
    }
}

/// A drag that starts sideways. SwiftUI's own drag gesture would stop the page from scrolling.
private struct SidewaysDrag: UIGestureRecognizerRepresentable {
    let moved: (CGPoint?) -> Void

    func makeUIGestureRecognizer(context: Context) -> SidewaysPanRecognizer {
        let recognizer = SidewaysPanRecognizer(target: nil, action: nil)
        recognizer.delegate = recognizer
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: SidewaysPanRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation)
        default: moved(nil)
        }
    }
}

private final class SidewaysPanRecognizer: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let speed = velocity(in: view)
        return abs(speed.x) > abs(speed.y)
    }

    /// The page's swipe back waits until this drag has failed, which a vertical one does at once.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        other is UIPanGestureRecognizer && !(other.view is UIScrollView)
    }
}
