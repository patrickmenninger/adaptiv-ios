import Charts
import SwiftUI
import UIKit

/// A tap or a sideways drag on a chart reads a place on its x axis; a vertical drag scrolls the page.
private struct ChartScrub: ViewModifier {
    @Binding var selected: Int?
    /// The index shown for an x value.
    let index: (Double) -> Int?

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        // A second tap on the place shown hides it.
                        let found = sample(at: location, proxy: proxy, geometry: geometry)
                        selected = found == selected ? nil : found
                    }
                    .gesture(
                        SidewaysDrag { location in
                            selected = sample(at: location, proxy: proxy, geometry: geometry)
                        })
            }
        }
    }

    private func sample(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Int? {
        guard let anchor = proxy.plotFrame else { return nil }
        let frame = geometry[anchor]
        let x = min(max(location.x - frame.minX, 0), frame.width)
        guard let value = proxy.value(atX: x, as: Double.self) else { return nil }
        return index(value)
    }
}

extension View {
    /// For a chart with a numeric x axis.
    func chartScrub(selected: Binding<Int?>, index: @escaping (Double) -> Int?) -> some View {
        modifier(ChartScrub(selected: selected, index: index))
    }
}

/// A drag that starts sideways. SwiftUI's own drag gesture would stop the page from scrolling.
private struct SidewaysDrag: UIGestureRecognizerRepresentable {
    let moved: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> SidewaysPanRecognizer {
        let recognizer = SidewaysPanRecognizer(target: nil, action: nil)
        recognizer.delegate = recognizer
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: SidewaysPanRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: moved(context.converter.localLocation)
        default: break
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
