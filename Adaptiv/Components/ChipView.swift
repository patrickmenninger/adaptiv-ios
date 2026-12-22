import SwiftUI

/// Filled pill for a status or a type.
struct ChipView: View {
    let text: String
    let foreground: Color
    let background: Color

    /// A tint of one colour, as for a workout type.
    init(_ text: String, color: Color) {
        self.init(text, foreground: color, background: color.opacity(0.16))
    }

    init(_ text: String, foreground: Color, background: Color) {
        self.text = text
        self.foreground = foreground
        self.background = background
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 2)
            .background(background, in: Capsule())
    }
}
