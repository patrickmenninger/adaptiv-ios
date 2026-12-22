import SwiftUI

/// Loading placeholder: pulsing card shapes, still when Reduce Motion is on.
struct LoadingCards: View {
    private let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(count: Int = 3) {
        self.count = count
    }

    var body: some View {
        Group {
            if reduceMotion {
                cards
            } else {
                cards.phaseAnimator([1.0, 0.5]) { content, opacity in
                    content.opacity(opacity)
                } animation: { _ in
                    .easeInOut(duration: 1)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private var cards: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.soft)
                    .frame(height: 80)
            }
        }
    }
}
