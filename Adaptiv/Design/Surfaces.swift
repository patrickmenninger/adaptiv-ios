import SwiftUI

/// The blue top of Home and the full screens: day in the light mode, night in the dark one.
struct Sky: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [Theme.skyTop, Theme.skyBottom], startPoint: .top, endPoint: .bottom)
                RadialGradient(
                    colors: [Theme.skyGlow, Theme.skyGlow.opacity(0)], center: UnitPoint(x: 0.88, y: 0),
                    startRadius: 0, endRadius: max(proxy.size.width * 0.95, 1))
            }
        }
        .ignoresSafeArea()
    }
}

/// The blue panel of what is happening now: today, the open exercise, the current step.
struct BluePanel: View {
    var cornerRadius: CGFloat = 28

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Theme.panelBottom)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [Theme.panelTop, Theme.panelTop.opacity(0)],
                            center: .topTrailing, startRadius: 0, endRadius: 320))
            }
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1).accessibilityHidden(true)
    }
}
