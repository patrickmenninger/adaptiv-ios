import SwiftUI

/// A remark, a warning or why something was refused: words with a line of its colour at their left.
struct NoticeView: View {
    enum Tone {
        case error, warning, info
    }

    let tone: Tone
    let text: String

    var body: some View {
        Text(text)
            .font(.dm(15))
            .foregroundStyle(foreground)
            .padding(.leading, 15)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5).fill(mark).frame(width: 3)
            }
    }

    private var foreground: Color {
        switch tone {
        case .error: Theme.danger
        case .warning: Theme.warn
        case .info: Theme.foreground
        }
    }

    private var mark: Color {
        switch tone {
        case .error: Theme.danger
        case .warning: Theme.warn
        case .info: Theme.structureText
        }
    }
}
