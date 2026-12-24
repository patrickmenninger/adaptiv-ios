import Foundation
import Testing

@testable import AdaptivKit

/// WCAG contrast of two opaque colours.
private func contrast(_ a: ThemeValue, _ b: ThemeValue) -> Double {
    func luminance(_ value: ThemeValue) -> Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(value.red) + 0.7152 * linear(value.green) + 0.0722 * linear(value.blue)
    }
    let (x, y) = (luminance(a), luminance(b))
    return (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

struct ThemePaletteTests {
    @Test(arguments: [true, false])
    func textCanBeRead(isDark: Bool) {
        func value(_ token: ThemeToken) -> ThemeValue { isDark ? token.dark : token.light }
        for text in [ThemeToken.text, .muted, .structureText, .danger, .warn, .good] {
            for ground in [ThemeToken.bg, .sheet] {
                #expect(contrast(value(text), value(ground)) >= 4.5, "\(text) on \(ground)")
            }
        }
        #expect(contrast(value(.onPrimary), value(.primary)) >= 4.5)
        #expect(contrast(value(.structureText), value(.pill)) >= 4.5)
        #expect(contrast(value(.skyText), value(.skyTop)) >= 4.5)
    }

    @Test(arguments: [ThemeToken.cLift, .cRun, .cSwim, .cBike])
    func sportsLookTheSameInBothModes(token: ThemeToken) {
        #expect(token.dark == token.light)
        #expect(contrast(token.light, ThemeToken.bg.light) >= 3)
        #expect(contrast(token.dark, ThemeToken.bg.dark) >= 3)
    }
}
