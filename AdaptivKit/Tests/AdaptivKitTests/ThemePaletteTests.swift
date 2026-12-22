import Testing

@testable import AdaptivKit

/// The values copied from the web app's `globals.css`, as written there.
private let darkCSS: [String: String] = [
    "bg": "#0a0c12",
    "home-top": "#0a0c12",
    "soft": "#1a1e27",
    "soft-2": "#242a37",
    "sheet": "#1a1e27",
    "text": "#eef1f6",
    "muted": "#a3abba",
    "muted-2": "#7f8899",
    "line": "rgba(255, 255, 255, 0.1)",
    "faint": "rgba(255, 255, 255, 0.07)",
    "cell": "rgba(255, 255, 255, 0.08)",
    "structure": "#4f5fe0",
    "structure-text": "#8492ff",
    "accent": "#ff6a4d",
    "accent-text": "#ff8a70",
    "good": "#2fd58a",
    "scrim": "rgba(0, 0, 0, 0.7)",
    "c-lift": "#9d7bff",
    "c-run": "#2fd58a",
    "c-swim": "#22c3e6",
    "c-bike": "#ffb020",
    "c-other": "#9aa0a8",
    "on-workout": "#000000",
    "danger": "#ff8a70",
    "warn": "#ffb020",
    "info": "#8492ff",
    "m-sleep": "#6f80ff",
    "m-hrv": "#ff5ca8",
    "m-battery": "#ffc23a",
    "m-rhr": "#22c3e6",
    "st-deep": "#4f58e8",
    "st-light": "#22a9d0",
    "st-rem": "#b04ae6",
    "st-awake": "#f2649f",
    "primary": "#ffffff",
    "on-primary": "#0a0c12",
]

private let lightCSS: [String: String] = [
    "bg": "#ffffff",
    "home-top": "#f2f3f6",
    "soft": "#f2f3f6",
    "soft-2": "#e4e7ee",
    "sheet": "#ffffff",
    "text": "#12151b",
    "muted": "#5d6472",
    "muted-2": "#6b7280",
    "line": "rgba(18, 21, 27, 0.1)",
    "faint": "rgba(18, 21, 27, 0.05)",
    "cell": "rgba(18, 21, 27, 0.05)",
    "structure": "#4f63d9",
    "structure-text": "#4357cc",
    "accent": "#e0452b",
    "accent-text": "#c43a22",
    "good": "#0a8550",
    "scrim": "rgba(0, 0, 0, 0.38)",
    "c-lift": "#7a55e0",
    "c-run": "#16a06a",
    "c-swim": "#0f80b0",
    "c-bike": "#c48a10",
    "c-other": "#7a808a",
    "on-workout": "#ffffff",
    "danger": "#c43a22",
    "warn": "#8a5a00",
    "info": "#4357cc",
    "m-sleep": "#4f63d9",
    "m-hrv": "#c2418f",
    "m-battery": "#b8860b",
    "m-rhr": "#0f80b0",
    "st-deep": "#3f49d6",
    "st-light": "#1590b5",
    "st-rem": "#9b3fd0",
    "st-awake": "#d94d8a",
    "primary": "#12151b",
    "on-primary": "#ffffff",
]

private func parse(_ css: String) -> ThemeValue? {
    if css.hasPrefix("#") {
        return UInt32(css.dropFirst(), radix: 16).map { ThemeValue($0) }
    }
    guard css.hasPrefix("rgba("), css.hasSuffix(")") else { return nil }
    let parts = css.dropFirst(5).dropLast().split(separator: ",")
        .compactMap { Double($0.filter { !$0.isWhitespace }) }
    guard parts.count == 4 else { return nil }
    let rgb = UInt32(parts[0]) << 16 | UInt32(parts[1]) << 8 | UInt32(parts[2])
    return ThemeValue(rgb, alpha: parts[3])
}

@Suite struct ThemePaletteTests {
    @Test func everyTokenIsPinnedInBothModes() {
        let names = Set(ThemeToken.allCases.map(\.rawValue))
        #expect(names == Set(darkCSS.keys))
        #expect(names == Set(lightCSS.keys))
    }

    @Test(arguments: ThemeToken.allCases)
    func valuesMatchTheStylesheet(token: ThemeToken) throws {
        let dark = try #require(darkCSS[token.rawValue].flatMap(parse))
        let light = try #require(lightCSS[token.rawValue].flatMap(parse))
        #expect(token.dark == dark)
        #expect(token.light == light)
    }

    @Test func componentsAreSplitFromTheHexValue() {
        let value = ThemeValue(0xFF8000, alpha: 0.5)
        #expect(value.red == 1)
        #expect(value.green == 128.0 / 255)
        #expect(value.blue == 0)
        #expect(value.alpha == 0.5)
    }
}
