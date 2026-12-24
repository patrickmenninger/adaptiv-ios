import SwiftUI

/// Loading placeholder: pulsing lines of a list, still when Reduce Motion is on.
struct LoadingCards: View {
    private let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(count: Int = 3) {
        self.count = count
    }

    var body: some View {
        Group {
            if reduceMotion {
                rows
            } else {
                rows.phaseAnimator([1.0, 0.5]) { content, opacity in
                    content.opacity(opacity)
                } animation: { _ in
                    .easeInOut(duration: 1)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    Capsule().fill(Theme.soft).frame(width: 170, height: 14)
                    Capsule().fill(Theme.soft).frame(width: 110, height: 11)
                }
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
}
