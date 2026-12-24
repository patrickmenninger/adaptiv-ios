import SwiftUI

/// DM Sans, the design's typeface, at sizes that follow the text size setting. The files are in `Shared/Fonts`
/// (SIL Open Font License) and named in each target's Info.plist.
extension Font {
    /// A size in points as the mockups give it.
    static func dm(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom(file(weight), size: size, relativeTo: style(for: size))
    }

    /// The system's text styles in the design's typeface.
    static func app(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        let (size, usual): (CGFloat, Font.Weight) =
            switch style {
            case .largeTitle: (32, .bold)
            case .title: (28, .bold)
            case .title2: (25, .bold)
            case .title3: (20, .bold)
            case .headline: (18, .bold)
            case .body: (17, .regular)
            case .callout: (16, .regular)
            case .subheadline: (15, .regular)
            case .footnote: (14, .regular)
            case .caption: (13, .regular)
            default: (12, .regular)
            }
        return .custom(file(weight ?? usual), size: size, relativeTo: style)
    }

    private static func file(_ weight: Font.Weight) -> String {
        switch weight {
        case .ultraLight, .thin, .light: "DMSans-Light"
        case .medium: "DMSans-Medium"
        case .semibold: "DMSans-SemiBold"
        case .bold, .heavy, .black: "DMSans-Bold"
        default: "DMSans-Regular"
        }
    }

    private static func style(for size: CGFloat) -> Font.TextStyle {
        switch size {
        case ..<13: .caption
        case ..<15: .footnote
        case ..<17: .subheadline
        case ..<20: .body
        case ..<26: .title3
        case ..<33: .title
        default: .largeTitle
        }
    }
}
