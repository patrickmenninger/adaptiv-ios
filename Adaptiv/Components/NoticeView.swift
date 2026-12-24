import SwiftUI

/// Tinted message card for warnings and blocked actions.
struct NoticeView: View {
    enum Tone {
        case error, warning, info
    }

    let tone: Tone
    let text: String

    var body: some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(foreground)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(background, in: shape)
            .overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
    }

    private var foreground: Color {
        switch tone {
        case .error: Theme.danger
        case .warning: Theme.warn
        case .info: Theme.foreground
        }
    }

    private var background: Color {
        switch tone {
        case .error: Theme.danger.opacity(0.1)
        case .warning: Theme.warn.opacity(0.1)
        case .info: Theme.cell
        }
    }

    private var border: Color {
        switch tone {
        case .error: Theme.danger.opacity(0.25)
        case .warning: Theme.warn.opacity(0.25)
        case .info: Theme.line
        }
    }
}
