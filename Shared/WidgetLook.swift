import AdaptivKit
import SwiftUI
import WidgetKit

/// The design's colours in a widget, light or dark as the phone is.
enum WidgetColor {
    static func token(_ token: ThemeToken) -> Color {
        let (light, dark) = (token.light, token.dark)
        return Color(
            uiColor: UIColor { traits in
                let value = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
            })
    }

    static let background = token(.sheet)
    static let text = token(.text)
    static let muted = token(.muted)
    static let line = token(.line)
    static let blue = token(.structureText)
    static let track = token(.soft2)
    static let pill = token(.pill)

    static func heat(_ level: Int) -> Color {
        token([.heat0, .heat1, .heat2, .heat3, .heat4][min(max(level, 0), 4)])
    }
}

/// Numbers and words of a widget do not grow with the text size: the space does not either.
extension View {
    func widgetText() -> some View { dynamicTypeSize(.large).lineLimit(1).minimumScaleFactor(0.6) }
}
